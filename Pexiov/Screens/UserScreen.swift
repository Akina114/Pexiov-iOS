import SwiftUI
import PexiovCore

/// 画师主页（对应原版 `UserScreen.kt`）：
/// 资料卡 + 插画 / 小说分段（作者发过小说时才出现；只写小说的作者默认停在小说页）；
/// 插画走瀑布流，小说整行，两边各自续页。
@MainActor
struct UserScreen: View {
    let userId: Int64

    @EnvironmentObject private var router: AppRouter
    @Environment(\.openURL) private var openURL
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var settings = SettingsStore.shared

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
    @State private var totalWorks: Int?
    @State private var loadMoreFailed = false
    @State private var illustLoadFailed = false
    @State private var novelLoadFailed = false
    @State private var loadGeneration: UInt64 = 0
    @State private var scrollOffset: CGFloat = 0
    @State private var selectedKind: UserContentKind = .illust
    @StateObject private var selection = MultiSelectState()

    private let repository = PixivRepository.shared

    private enum UserContentKind {
        case illust, novel
    }

    private var shownWorks: [Illust] {
        ContentFilter.visible(works)
    }

    private var shownNovels: [Novel] {
        novels.filter { ContentFilter.visible($0) }
    }

    private var hasNovels: Bool {
        !novelIds.isEmpty
    }

    private var showingNovels: Bool {
        hasNovels && selectedKind == .novel
    }

    private var metaText: String {
        var text = "UID \(userId)"
        if let profile {
            text += L10n.userFollowing(String(describing: profile.following))
        }
        let total = max(totalWorks ?? 0, shownWorks.count + shownNovels.count)
        if total > 0 {
            text += L10n.userWorks(String(describing: total))
        }
        return text
    }

    var body: some View {
        let horizontal: CGFloat = 16
        let columns = settings.gridColumns
        let availWidth = max(1, metrics.contentWidth - horizontal * 2)
        let showBackToTop = scrollOffset > 280
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ScrollOffsetReporter()
                            .id("user-top")
                        LazyVStack(alignment: .leading, spacing: 12) {
                            profileCard

                            if hasNovels && !loading {
                                NexioSegmentedControl(
                                    options: [L10n.commonIllustration, L10n.commonNovel],
                                    selectedIndex: showingNovels ? 1 : 0,
                                    selectOnPress: true,
                                    onSelect: { index in
                                        selection.cancel()
                                        selectedKind = index == 0 ? .illust : .novel
                                    }
                                )
                            }

                            if loading {
                                ProgressView()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 48)
                                    .transition(.opacity)
                            }

                            if let error {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(error)
                                        .font(.system(size: 14))
                                        .foregroundStyle(colors.onSurfaceVariant)
                                    FlatTextButton(text: L10n.commonRetry, primary: true) {
                                        Task { await load() }
                                    }
                                }
                            }

                            if !loading && currentRawIsEmpty && error == nil {
                                if showingNovels ? novelLoadFailed : illustLoadFailed {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(L10n.commonCouldnTLoadPleaseTry)
                                            .font(.system(size: 12))
                                            .foregroundStyle(colors.onSurfaceVariant)
                                        FlatTextButton(text: L10n.commonRetry, primary: true) {
                                            Task { await load() }
                                        }
                                    }
                                } else {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(currentEmptyText)
                                            .font(.system(size: 12))
                                            .foregroundStyle(colors.onSurfaceVariant)
                                        if !auth.isLoggedIn && !showingNovels {
                                            FlatTextButton(text: L10n.commonSignIn, primary: true) {
                                                router.push(.login)
                                            }
                                        }
                                    }
                                }
                            }

                            if !showingNovels {
                                if columns <= 1 {
                                    LazyVStack(spacing: 10) {
                                        ForEach(shownWorks) { illust in
                                            IllustCard(
                                                illust: illust,
                                                selectionMode: selection.editing,
                                                isSelected: selection.selectedIds.contains(illust.id),
                                                onLongPress: { selection.begin(illust) }
                                            ) {
                                                if selection.editing {
                                                    selection.toggle(illust)
                                                } else {
                                                    router.pushDetail(illust, sourceContext: ZoomContext.user(userId))
                                                }
                                            }
                                        }
                                    }
                                    .transition(.opacity)
                                } else {
                                    MasonryGrid(
                                        items: shownWorks,
                                        columns: columns,
                                        availableWidth: availWidth,
                                        spacing: 10,
                                        rowScale: settings.gridRowScale
                                    ) { illust in
                                        IllustTile(
                                            illust: illust,
                                            selectionMode: selection.editing,
                                            isSelected: selection.selectedIds.contains(illust.id),
                                            onLongPress: { selection.begin(illust) }
                                        ) {
                                            if selection.editing {
                                                selection.toggle(illust)
                                            } else {
                                                router.pushDetail(illust, sourceContext: ZoomContext.user(userId))
                                            }
                                        }
                                    }
                                    .transition(.opacity)
                                }
                                if !shownWorks.isEmpty {
                                    tail
                                }
                            } else {
                                LazyVStack(spacing: 10) {
                                    ForEach(shownNovels) { novel in
                                        NovelCard(novel: novel) {
                                            router.push(.novel(novel))
                                        }
                                    }
                                }
                                .transition(.opacity)
                                if !shownNovels.isEmpty {
                                    tail
                                }
                            }

                            Spacer().frame(height: 24)
                        }
                        .padding(.horizontal, horizontal)
                        .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                    }
                }
                .trackScrollOffset { scrollOffset = $0 }
                .overlay(alignment: .bottomTrailing) {
                    if showBackToTop {
                        GlassIconButton(systemName: "arrow.up", label: L10n.detailBackToTop, size: 36, iconSize: 15) {
                            if reduceMotion {
                                proxy.scrollTo("user-top", anchor: .top)
                            } else {
                                withAnimation(.easeInOut(duration: 0.32)) {
                                    proxy.scrollTo("user-top", anchor: .top)
                                }
                            }
                        }
                        .padding(.trailing, 16)
                        // ScrollView 内容已避让底部安全区，这里留 56pt 视觉边距，位置继续上移。
                        .padding(.bottom, 56)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    }
                }
                .animation(.easeOut(duration: 0.18), value: showBackToTop)
            }

            DetailTopBar(
                title: profile?.name ?? L10n.commonArtist,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "safari", label: L10n.commonOpenInBrowser) {
                        if let url = URL(string: "https://www.pixiv.net/users/\(userId)") {
                            WebBrowserPolicy.openExternal(url)
                        }
                    }
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .overlay {
            if !showingNovels {
                MultiSelectOverlay(
                    state: selection,
                    allItems: shownWorks,
                    favoriteTitle: L10n.commonBookmarks2,
                    onFavorite: { await MultiSelectActions.favorite($0) },
                    onDownload: { await MultiSelectActions.download($0) },
                    bottomInset: 20
                )
            }
        }
        .environment(\.pexiovZoomContext, ZoomContext.user(userId))
        .task(id: userId) {
            await load()
        }
    }

    private var currentRawIsEmpty: Bool {
        showingNovels ? novels.isEmpty : works.isEmpty
    }

    private var currentEmptyText: String {
        if showingNovels {
            return !novels.isEmpty
                ? L10n.userNoNovelsUnderCurrentFilters
                : L10n.userThisArtistHasNoPublic2
        }
        if !works.isEmpty {
            return L10n.rankingNoWorksToShowWith
        }
        if hasNovels {
            return L10n.userThisArtistHasNoPublic3
        }
        return auth.isLoggedIn
            ? L10n.userThisArtistHasNoPublic
            : L10n.userSignInToLoadThis
    }

    private var currentEnd: Bool {
        showingNovels ? novelsEnd : illustEnd
    }

    private var currentLoadingMore: Bool {
        showingNovels ? novelsLoadingMore : loadingMore
    }

    @ViewBuilder
    private var tail: some View {
        if currentLoadingMore {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        } else if currentEnd {
            Text(L10n.userAllWorksAreHere)
                .font(.system(size: 10.5))
                .foregroundStyle(colors.onSurfaceVariant)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        } else if loadMoreFailed {
            VStack(spacing: 8) {
                Text(L10n.commonCouldnTLoadPleaseTry)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                FlatTextButton(text: L10n.commonRetry) {
                    Task { await loadMoreSelected() }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .onAppear {
                    Task { await loadMoreSelected() }
                }
        }
    }

    private func load() async {
        loadGeneration &+= 1
        let token = loadGeneration
        let targetUser = userId
        selection.cancel()
        loading = true
        selectedKind = .illust
        error = nil
        totalWorks = nil
        loadMoreFailed = false
        illustLoadFailed = false
        novelLoadFailed = false
        illustNext = nil
        illustEnd = false
        novelIds = []
        novelCursor = 0
        novelsEnd = false
        novels = []
        loadingMore = false
        novelsLoadingMore = false

        let loadedProfile = await repository.userProfile(userId: targetUser)
        guard !Task.isCancelled, token == loadGeneration, userId == targetUser else { return }
        let batch: RecommendBatch
        var illustFailure: Error?
        do {
            batch = try await repository.userIllustsBatch(userId: targetUser)
        } catch is CancellationError {
            return
        } catch {
            batch = RecommendBatch(items: [], nextUrl: nil)
            illustFailure = error
        }
        guard !Task.isCancelled, token == loadGeneration, userId == targetUser else { return }
        let summary = await repository.userWorkSummary(userId: targetUser)
        guard !Task.isCancelled, token == loadGeneration, userId == targetUser else { return }
        let ids = summary?.novelIds ?? []
        let first = Array(ids.prefix(30))
        let loadedNovels: [Novel]
        var novelsFailure: Error?
        do {
            loadedNovels = try await repository.userNovels(userId: targetUser, ids: first)
        } catch is CancellationError {
            return
        } catch {
            loadedNovels = []
            novelsFailure = error
        }
        guard !Task.isCancelled, token == loadGeneration, userId == targetUser else { return }

        HistoryStore.shared.record(
            kind: .user,
            id: String(targetUser),
            title: loadedProfile?.name ?? L10n.userArtist(String(describing: targetUser)),
            cover: loadedProfile?.avatarUrl ?? ""
        )
        withAnimation(.easeOut(duration: 0.2)) {
            profile = loadedProfile
            totalWorks = summary.map { $0.illustCount + $0.novelIds.count }
            works = batch.items
            illustNext = illustFailure == nil ? batch.nextUrl : PixivUrls.userIllusts(targetUser)
            illustEnd = (illustFailure == nil && batch.nextUrl == nil) || (!auth.isLoggedIn && illustFailure != nil)
            illustLoadFailed = illustFailure != nil && auth.isLoggedIn
            novelIds = ids
            novels = loadedNovels
            novelCursor = novelsFailure == nil ? first.count : 0
            novelsEnd = ids.isEmpty || (novelsFailure == nil && novelCursor >= ids.count)
            novelLoadFailed = novelsFailure != nil
            selectedKind = (!ids.isEmpty && batch.items.isEmpty) ? .novel : .illust
            if batch.items.isEmpty && loadedNovels.isEmpty {
                if illustLoadFailed || novelLoadFailed {
                    error = nil
                } else if loadedProfile == nil {
                    error = ErrorText.of(message: L10n.novelCouldnTLoad)
                }
            }
            loading = false
        }
    }

    /// 按当前分段触发一次续页：插画按 next_url 翻页，小说按 id 分批水合。
    private func loadMoreSelected() async {
        loadMoreFailed = false
        if showingNovels {
            await loadMoreNovels()
        } else {
            await loadMoreIllusts()
        }
    }

    private func loadMoreIllusts() async {
        guard let cursor = illustNext, !loadingMore, !illustEnd else { return }
        let token = loadGeneration
        let targetUser = userId
        loadingMore = true
        defer {
            if token == loadGeneration { loadingMore = false }
        }
        do {
            let batch = try await repository.userIllustsBatch(userId: targetUser, nextUrl: cursor)
            guard !Task.isCancelled, token == loadGeneration, userId == targetUser else { return }
            var seen = Set(works.map(\.id))
            var nextRank = works.count + 1
            for item in batch.items where seen.insert(item.id).inserted {
                var ranked = item
                ranked.rank = nextRank
                works.append(ranked)
                nextRank += 1
            }
            if let next = batch.nextUrl, next != cursor {
                illustNext = next
            } else {
                illustNext = nil
                illustEnd = true
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, token == loadGeneration, userId == targetUser else { return }
            AppLog.network.error("artist illusts page failed: \(String(describing: error), privacy: .public)")
            loadMoreFailed = true
        }
    }

    private func loadMoreNovels() async {
        guard !novelsLoadingMore, !novelsEnd else { return }
        let batchIds = Array(novelIds.dropFirst(novelCursor).prefix(30))
        guard !batchIds.isEmpty else {
            novelsEnd = true
            return
        }
        let token = loadGeneration
        let targetUser = userId
        novelsLoadingMore = true
        defer {
            if token == loadGeneration { novelsLoadingMore = false }
        }
        do {
            let loaded = try await repository.userNovels(userId: targetUser, ids: batchIds)
            guard !Task.isCancelled, token == loadGeneration, userId == targetUser else { return }
            var seen = Set(novels.map(\.id))
            novels.append(contentsOf: loaded.filter { seen.insert($0.id).inserted })
            novelCursor += batchIds.count
            novelsEnd = novelCursor >= novelIds.count
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, token == loadGeneration, userId == targetUser else { return }
            loadMoreFailed = true
        }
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
                        Text(profile?.name ?? L10n.userArtist(String(describing: userId)))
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
                if let entry = MuteEntry.user(id: userId, name: profile?.name ?? L10n.userArtist(String(describing: userId))) {
                    HStack {
                        Spacer(minLength: 0)
                        if mutes.contains(entry) {
                            Text(L10n.userThisArtistIsMuted)
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                        } else {
                            Button {
                                Haptics.shared.impact(.light)
                                mutes.setMuted(entry, true)
                                router.pop()
                            } label: {
                                Text(L10n.commonMuteArtist)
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

