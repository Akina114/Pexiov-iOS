import SwiftUI
import PexiovCore

/// 画师主页（对应原版 `UserScreen.kt`）：
/// 资料卡（头像 56dp、名字、UID / 关注数 / 作品数、简介、关注按钮）+ 两列作品瀑布流。
@MainActor
struct UserScreen: View {
    let userId: Int64

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared

    @State private var profile: UserProfile?
    @State private var works: [Illust] = []
    @State private var loading = true
    @State private var error: String?
    @State private var scrollOffset: CGFloat = 0

    private let repository = PixivRepository.shared

    private var shownWorks: [Illust] {
        ContentFilter.visible(works)
    }

    private var metaText: String {
        var text = "UID \(userId)"
        if let profile {
            text += " · 关注 \(profile.following)"
        }
        if !shownWorks.isEmpty {
            text += " · 作品 \(shownWorks.count)"
        }
        return text
    }

    var body: some View {
        let horizontal: CGFloat = 16
        let workColumns = 2
        let availWidth = max(1, metrics.contentWidth - horizontal * 2)
        let items = shownWorks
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
                                Text(!works.isEmpty
                                     ? "当前过滤设置下没有可显示的作品"
                                     : (auth.isLoggedIn
                                        ? "这位画师没有公开的插画作品（可能只发小说）"
                                        : "登录后才能拉取画师的作品列表"))
                                    .font(.system(size: 12))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                if !auth.isLoggedIn {
                                    FlatTextButton(text: "去登录", primary: true) {
                                        router.push(.login)
                                    }
                                }
                            }
                        }

                        // 两列作品瀑布流：按最短列优先排布，短卡不会在行尾留下大块空白
                        if !items.isEmpty {
                            MasonryGrid(
                                items: items,
                                columns: workColumns,
                                availableWidth: availWidth,
                                spacing: 10,
                                heightFor: { illust, colWidth in
                                    Masonry.tileHeight(
                                        illust,
                                        columnWidth: colWidth,
                                        rowScale: settings.gridRowScale,
                                        columns: workColumns
                                    )
                                }
                            ) { illust in
                                IllustTile(illust: illust) {
                                    router.pushDetail(illust, sourceContext: ZoomContext.user(userId))
                                }
                            }
                            .transition(.opacity)
                        }

                        Spacer().frame(height: 24)
                    }
                    .padding(.horizontal, horizontal)
                    .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                }
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: profile?.name ?? "画师",
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .environment(\.pexiovZoomContext, ZoomContext.user(userId))
        .task(id: userId) {
            loading = true
            error = nil
            let loadedProfile = await repository.userProfile(userId: userId)
            let loadedWorks = await repository.userIllusts(userId: userId)
            HistoryStore.shared.record(
                kind: .user,
                id: String(userId),
                title: loadedProfile?.name ?? "画师 \(userId)",
                cover: loadedProfile?.avatarUrl ?? ""
            )
            withAnimation(.easeOut(duration: 0.2)) {
                profile = loadedProfile
                works = loadedWorks
                if loadedProfile == nil && loadedWorks.isEmpty {
                    error = ErrorText.of(message: "加载失败")
                }
                loading = false
            }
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
                        Text(profile?.name ?? "画师 \(userId)")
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
                    Text(comment)
                        .font(.system(size: 13))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineSpacing(4)
                        .lineLimit(6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let entry = MuteEntry.user(id: userId, name: profile?.name ?? "画师 \(userId)") {
                    HStack {
                        Spacer(minLength: 0)
                        if mutes.contains(entry) {
                            Text("已屏蔽此画师")
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                        } else {
                            Button {
                                Haptics.shared.impact(.light)
                                mutes.setMuted(entry, true)
                                router.pop()
                            } label: {
                                Text("屏蔽画师")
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
