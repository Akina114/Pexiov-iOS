import SwiftUI
import PexiovCore

/// 画师主页（对应原版 `UserScreen.kt`）：
/// 资料卡（头像 56dp、名字、UID / 关注数 / 作品数、简介、关注按钮）+ 两列作品（每两个一行）。
@MainActor
struct UserScreen: View {
    let userId: Int64

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var auth = AuthManager.shared

    @State private var profile: UserProfile?
    @State private var works: [Illust] = []
    @State private var loading = true
    @State private var error: String?
    @State private var scrollOffset: CGFloat = 0

    private let repository = PixivRepository.shared

    private var metaText: String {
        var text = "UID \(userId)"
        if let profile {
            text += " · 关注 \(profile.following)"
        }
        if !works.isEmpty {
            text += " · 作品 \(works.count)"
        }
        return text
    }

    var body: some View {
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

                        if !loading && works.isEmpty && error == nil {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(auth.isLoggedIn
                                     ? "这位画师没有公开的插画作品（可能只发小说）"
                                     : "登录后才能拉取画师的作品列表")
                                    .font(.system(size: 12))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                if !auth.isLoggedIn {
                                    FlatTextButton(text: "去登录", primary: true) {
                                        router.push(.login)
                                    }
                                }
                            }
                        }

                        // 两列作品：每两个一行
                        ForEach(0..<rowCount, id: \.self) { rowIndex in
                            let left = works.indices.contains(rowIndex * 2) ? works[rowIndex * 2] : nil
                            let right = works.indices.contains(rowIndex * 2 + 1) ? works[rowIndex * 2 + 1] : nil
                            HStack(alignment: .top, spacing: 10) {
                                if let left {
                                    IllustTile(illust: left) {
                                        router.pushDetail(left, sourceContext: ZoomContext.user(userId))
                                    }
                                    .frame(maxWidth: .infinity)
                                } else {
                                    Spacer().frame(maxWidth: .infinity)
                                }
                                if let right {
                                    IllustTile(illust: right) {
                                        router.pushDetail(right, sourceContext: ZoomContext.user(userId))
                                    }
                                    .frame(maxWidth: .infinity)
                                } else {
                                    Spacer().frame(maxWidth: .infinity)
                                }
                            }
                            .transition(.opacity)
                        }

                        Spacer().frame(height: 24)
                    }
                    .padding(.horizontal, 16)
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

    private var rowCount: Int {
        (works.count + 1) / 2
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
            }
        }
    }
}
