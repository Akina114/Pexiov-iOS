import SwiftUI
import PexiovCore

/// 画师主页（对应原版 `UserScreen.kt`）：
/// 资料卡（头像 56dp、名字、UID / 关注数 / 作品数、简介、关注按钮）+ 两列作品瀑布流。
@MainActor
struct UserScreen: View {
    let userId: Int64

    @EnvironmentObject private var router: AppRouter
    @Environment(\.openURL) private var openURL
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
            text += I18n.f(" · 关注 {0}", String(describing: profile.following))
        }
        if !shownWorks.isEmpty {
            text += I18n.f(" · 作品 {0}", String(describing: shownWorks.count))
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
                                     ? I18n.t("当前过滤设置下没有可显示的作品")
                                     : (auth.isLoggedIn
                                        ? I18n.t("这位画师没有公开的插画作品（可能只发小说）")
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
            loading = true
            error = nil
            let loadedProfile = await repository.userProfile(userId: userId)
            let loadedWorks = await repository.userIllusts(userId: userId)
            HistoryStore.shared.record(
                kind: .user,
                id: String(userId),
                title: loadedProfile?.name ?? I18n.f("画师 {0}", String(describing: userId)),
                cover: loadedProfile?.avatarUrl ?? ""
            )
            withAnimation(.easeOut(duration: 0.2)) {
                profile = loadedProfile
                works = loadedWorks
                if loadedProfile == nil && loadedWorks.isEmpty {
                    error = ErrorText.of(message: I18n.t("加载失败"))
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
                    Text(comment)
                        .font(.system(size: 13))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineSpacing(4)
                        .lineLimit(6)
                        .fixedSize(horizontal: false, vertical: true)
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
