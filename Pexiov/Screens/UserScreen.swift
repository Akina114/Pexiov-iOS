import SwiftUI
import PexiovCore

/// 画师主页（对应原版 `UserScreen.kt`）：
/// 资料卡 + 插画 / 漫画 / 小说按发布时间倒序混排；插画两列，小说整行，两边各自续页。
@MainActor
struct UserScreen: View {
    let userId: Int64

    @EnvironmentObject private var router: AppRouter
    @Environment(\.openURL) private var openURL
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var mutes = MuteStore.shared

    @State private var profile: UserProfile?
    @State private var works: [Illust] = []
    @State private var novels: [Novel] = []
    @State private var loading = true
    @State private var loadingMore = false
    @State private var novelsLoadingMore = false
    @State private var illustEnd = false
    @State private var novelsEnd = false
    @State private var illustNext: String?
    @State private var novelIds: [Int64] = []
    @State private var novelCursor = 0
    @State private var error: String?
    @State private var scrollOffset: CGFloat = 0

    private let repository = PixivRepository.shared

    private var shownWorks: [Illust] {
        ContentFilter.visible(works)
    }

    private var shownNovels: [Novel] {
        novels.filter { ContentFilter.visible($0) }
    }

    private var mixedItems: [UserMixedItem] {
        let arts = shownWorks.map { UserMixedItem.art($0, time: Self.isoMillis($0.createDate)) }
        let books = shownNovels.map { UserMixedItem.book($0, time: Self.isoMillis($0.createDate)) }
        return (arts + books).sorted { $0.time > $1.time }
    }

    private var mixedRows: [UserMixedRow] {
        var out: [UserMixedRow] = []
        var buffer: [Illust] = []
        func flush() {
            guard !buffer.isEmpty else { return }
            out.append(.arts(buffer))
            buffer.removeAll()
        }
        for item in mixedItems {
            switch item {
            case .art(let illust, _):
                buffer.append(illust)
                if buffer.count == 2 { flush() }
            case .book(let novel, _):
                flush()
                out.append(.novel(novel))
            }
        }
        flush()
        return out
    }

    private var metaText: String {
        var text = "UID \(userId)"
        if let profile {
            text += I18n.f(" · 关注 {0}", String(describing: profile.following))
        }
        let total = shownWorks.count + shownNovels.count
        if total > 0 {
            text += I18n.f(" · 作品 {0}", String(describing: total))
        }
        return text
    }

    var body: some View {
        let horizontal: CGFloat = 16
        let items = mixedItems
        let rows = mixedRows
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    LazyVStack(alignment: .leading, spacing: 12) {
                        profileCard

                        if loading {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 48)
                                .transition(.opacity)
                        }

                        if let error {
                            Text(error)
                                .font(.system(size: 14))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }

                        if !loading && items.isEmpty && error == nil {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(!works.isEmpty || !novels.isEmpty
                                     ? I18n.t("当前过滤设置下没有可显示的作品")
                                     : (auth.isLoggedIn
                                        ? I18n.t("这位画师没有公开的作品")
                                        : I18n.t("登录后才能拉取画师的作品列表")))
                                    .font(.system(size: 12))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                if !auth.isLoggedIn {
                                    FlatTextButton(text: I18n.t("去登录"), primary: true) {
                                        router.push(.login)
                                    }
                                }
                            }
                        }

                        ForEach(rows) { row in
                            switch row {
                            case .arts(let arts):
                                HStack(alignment: .top, spacing: 10) {
                                    ForEach(arts) { illust in
                                        IllustTile(illust: illust) {
                                            router.pushDetail(illust, sourceContext: ZoomContext.user(userId))
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                    if arts.count == 1 {
                                        Spacer(minLength: 0)
                                            .frame(maxWidth: .infinity)
                                    }
                                }
                                .transition(.opacity)
                            case .novel(let novel):
                                NovelCard(novel: novel) {
                                    router.push(.novel(novel))
                                }
                                .transition(.opacity)
                            }
                        }

                        if !items.isEmpty {
                            tail(loadingMore: loadingMore || novelsLoadingMore)
                        }

                        Spacer().frame(height: 24)
                    }
                    .padding(.horizontal, horizontal)
                    .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                }
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: profile?.name ?? I18n.t("画师"),
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "safari", label: I18n.t("在浏览器打开")) {
                        if let url = URL(string: "https://www.pixiv.net/users/\(userId)") {
                            openURL(url)
                        }
                    }
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .environment(\.pexiovZoomContext, ZoomContext.user(userId))
        .task(id: userId) {
            await load()
        }
    }

    @ViewBuilder
    private func tail(loadingMore: Bool) -> some View {
        if loadingMore {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        } else if illustEnd && novelsEnd {
            Text(I18n.t("作品都在这儿了喵"))
                .font(.system(size: 10.5))
                .foregroundStyle(colors.onSurfaceVariant)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .task {
                    await loadMoreIllusts()
                    await loadMoreNovels()
                }
        }
    }

    private func load() async {
        loading = true
        error = nil
        illustNext = nil
        illustEnd = false
        novelIds = []
        novelCursor = 0
        novelsEnd = false
        novels = []
        loadingMore = false
        novelsLoadingMore = false

        let loadedProfile = await repository.userProfile(userId: userId)
        let batch = (try? await repository.userIllustsBatch(userId: userId)) ?? RecommendBatch(items: [], nextUrl: nil)
        let ids = await repository.userNovelIds(userId: userId)
        let first = Array(ids.prefix(30))
        let loadedNovels = await repository.userNovels(userId: userId, ids: first)

        HistoryStore.shared.record(
            kind: .user,
            id: String(userId),
            title: loadedProfile?.name ?? I18n.f("画师 {0}", String(describing: userId)),
            cover: loadedProfile?.avatarUrl ?? ""
        )
        withAnimation(.easeOut(duration: 0.2)) {
            profile = loadedProfile
            works = batch.items
            illustNext = batch.nextUrl
            illustEnd = batch.nextUrl == nil
            novelIds = ids
            novels = loadedNovels
            novelCursor = first.count
            novelsEnd = novelCursor >= ids.count
            if loadedProfile == nil && batch.items.isEmpty && loadedNovels.isEmpty {
                error = ErrorText.of(message: I18n.t("加载失败"))
            }
            loading = false
        }
    }

    private func loadMoreIllusts() async {
        guard let cursor = illustNext, !loadingMore, !illustEnd else { return }
        loadingMore = true
        let batch = (try? await repository.userIllustsBatch(userId: userId, nextUrl: cursor)) ?? RecommendBatch(items: [], nextUrl: nil)
        var seen = Set(works.map(\.id))
        works.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
        illustNext = batch.nextUrl == cursor ? nil : batch.nextUrl
        if illustNext == nil { illustEnd = true }
        loadingMore = false
    }

    private func loadMoreNovels() async {
        guard !novelsLoadingMore, !novelsEnd else { return }
        let batchIds = Array(novelIds.dropFirst(novelCursor).prefix(30))
        guard !batchIds.isEmpty else {
            novelsEnd = true
            return
        }
        novelsLoadingMore = true
        let loaded = await repository.userNovels(userId: userId, ids: batchIds)
        var seen = Set(novels.map(\.id))
        novels.append(contentsOf: loaded.filter { seen.insert($0.id).inserted })
        novelCursor += batchIds.count
        novelsEnd = novelCursor >= novelIds.count
        novelsLoadingMore = false
    }

    private static func isoMillis(_ date: String) -> Double {
        guard !date.isEmpty else { return 0 }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let value = formatter.date(from: date)?.timeIntervalSince1970 { return value }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: date)?.timeIntervalSince1970 ?? 0
    }

    @ViewBuilder
    private var profileCard: some View {
        NexioCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    RemoteImage(url: profile?.avatarUrl ?? "", contentMode: .fill) {
                        colors.surfaceVariant
                    }
                    .frame(width: 56, height: 56)
                    .clipShape(Circle())
                    .background(Circle().fill(colors.surfaceVariant))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile?.name ?? I18n.f("画师 {0}", String(describing: userId)))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(1)
                        Text(metaText)
                            .font(.system(size: 10.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    FollowButton(userId: userId)
                }
                if let comment = profile?.comment, !comment.isEmpty {
                    BioText(text: comment)
                }
                if let entry = MuteEntry.user(id: userId, name: profile?.name ?? I18n.f("画师 {0}", String(describing: userId))) {
                    HStack {
                        Spacer(minLength: 0)
                        if mutes.contains(entry) {
                            Text(I18n.t("已屏蔽此画师"))
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                        } else {
                            Button {
                                Haptics.shared.impact(.light)
                                mutes.setMuted(entry, true)
                                router.pop()
                            } label: {
                                Text(I18n.t("屏蔽画师"))
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(colors.onSurface.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

private enum UserMixedItem {
    case art(Illust, time: Double)
    case book(Novel, time: Double)

    var time: Double {
        switch self {
        case .art(_, let time): return time
        case .book(_, let time): return time
        }
    }
}

private enum UserMixedRow: Identifiable {
    case arts([Illust])
    case novel(Novel)

    var id: String {
        switch self {
        case .arts(let items): return "a-" + items.map { String($0.id) }.joined(separator: "-")
        case .novel(let novel): return "n-\(novel.id)"
        }
    }
}
