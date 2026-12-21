import SwiftUI
import PexiovCore

/// 星标页（对应原版 `FavoritesScreen.kt`）：本地收藏；登录后可与账号收藏合并。
@MainActor
struct FavoritesScreen: View {
    let onOpenDetail: (Illust) -> Void
    var onScrollOffset: (CGFloat) -> Void = { _ in }

    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var favorites = FavoritesStore.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors

    private var shownItems: [Illust] {
        ContentFilter.visible(favorites.items)
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    LazyVStack(spacing: 10) {
                        HStack {
                            Text(auth.isLoggedIn ? "星标 · 已同步账号 \(auth.userName)" : "星标 · 本地")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(colors.onSurfaceVariant)
                            Spacer()
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 6)

                        if shownItems.isEmpty {
                            NexioCard(cornerRadius: 20, padding: 16) {
                                Text(favorites.items.isEmpty
                                     ? "还没有收藏，进作品详情页点右上角的星"
                                     : "当前过滤设置下没有可显示的收藏")
                                    .font(.system(size: 12))
                                    .foregroundStyle(colors.onSurfaceVariant)
                            }
                        } else {
                            ForEach(shownItems) { illust in
                                IllustCard(illust: illust) { onOpenDetail(illust) }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, mainTopPadding(metrics))
                    .padding(.bottom, mainBottomPadding(metrics))
                }
            }
            .trackScrollOffset { onScrollOffset($0) }
        }
    }
}
