import SwiftUI
import PexiovCore

/// 首页推荐（对应原版 `RecommendScreen.kt`）：
/// 登录后取 v1/illust/recommended（按账号口味）；未登录提示去登录。
/// 下拉刷新 + 上滑触底按 next_url 续页（去重追加、序号续编）。
@MainActor
struct RecommendScreen: View {
    @ObservedObject var viewModel: RecommendViewModel
    let onOpenDetail: (Illust) -> Void
    let onOpenLogin: () -> Void
    var onOpenPixivision: (PixivisionItem) -> Void = { _ in }
    var onScrollOffset: (CGFloat) -> Void = { _ in }

    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @State private var scrollOffset: CGFloat = 0

    /// 统一过 R-18 / R-18G / AI / 本地屏蔽过滤后的展示列表。
    private var shownItems: [Illust] {
        ContentFilter.visible(viewModel.items)
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            content
        }
        .onChange(of: auth.isLoggedIn, initial: true) { _, loggedIn in
            if loggedIn {
                viewModel.ensureLoaded()
            } else {
                viewModel.clear()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if !auth.isLoggedIn {
            VStack(spacing: 12) {
                Text(I18n.t("登录后查看专属推荐"))
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurfaceVariant)
                FlatTextButton(text: I18n.t("去登录")) { onOpenLogin() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(20)
        } else if let error = viewModel.error, viewModel.items.isEmpty {
            VStack(spacing: 12) {
                Text(error)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                FlatTextButton(text: I18n.t("重试")) { viewModel.load() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
        } else if shownItems.isEmpty && viewModel.loaded {
            ScrollView(showsIndicators: false) {
                StateCard(text: viewModel.items.isEmpty ? I18n.t("暂时没有推荐，待会儿再来看看") : I18n.t("当前过滤设置下没有可显示的推荐"))
                    .padding(.horizontal, 20)
                    .padding(.top, mainTopPadding(metrics) + 8)
                    .padding(.bottom, mainBottomPadding(metrics))
            }
            .refreshable {
                await viewModel.refreshAsync()
            }
        } else {
            feed
        }
    }

    @ViewBuilder
    private var feed: some View {
        let items = shownItems
        let columns = settings.gridColumns
        let topPadding = mainTopPadding(metrics)
        let bottomPadding = mainBottomPadding(metrics)
        let horizontal: CGFloat = 16
        let availWidth = metrics.contentWidth - horizontal * 2

        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ScrollOffsetReporter()
                VStack(spacing: 0) {
                    if !viewModel.pixivision.isEmpty {
                        PixivisionCarousel(
                            items: viewModel.pixivision,
                            width: availWidth,
                            onOpen: onOpenPixivision
                        )
                        .padding(.bottom, 10)
                    }
                    if columns <= 1 {
                        LazyVStack(spacing: 10) {
                            if viewModel.items.isEmpty {
                                ForEach(0..<4, id: \.self) { _ in TileSkeleton() }
                            } else {
                                ForEach(Array(items.enumerated()), id: \.offset) { index, illust in
                                    IllustCard(illust: illust) { onOpenDetail(illust) }
                                        .onAppear {
                                            if index >= items.count - 3 {
                                                viewModel.loadMore()
                                            }
                                        }
                                }
                                RecommendFooter(
                                    loadingMore: viewModel.loadingMore,
                                    endReached: viewModel.endReached
                                )
                            }
                        }
                    } else {
                        if viewModel.items.isEmpty {
                            SkeletonGrid(columns: columns)
                        } else {
                            MasonryGrid(
                                items: items,
                                columns: columns,
                                availableWidth: availWidth,
                                spacing: 10,
                                heightFor: { illust, colWidth in
                                    Masonry.tileHeight(
                                        illust,
                                        columnWidth: colWidth,
                                        rowScale: settings.gridRowScale,
                                        columns: columns
                                    )
                                }
                            ) { illust in
                                IllustTile(illust: illust) { onOpenDetail(illust) }
                                    .onAppear {
                                        if let index = items.firstIndex(where: { $0.id == illust.id }),
                                           index >= items.count - columns * 2 {
                                            viewModel.loadMore()
                                        }
                                    }
                            }
                            RecommendFooter(
                                loadingMore: viewModel.loadingMore,
                                endReached: viewModel.endReached
                            )
                        }
                    }
                }
                .padding(.horizontal, horizontal)
                .padding(.top, topPadding)
                .padding(.bottom, bottomPadding)
            }
        }
        .trackScrollOffset { scrolled in
            scrollOffset = scrolled
            onScrollOffset(scrolled)
        }
        .refreshable {
            await viewModel.refreshAsync()
        }
    }
}

/// 推荐列表尾部：加载中转圈 / 到底提示。
@MainActor
struct RecommendFooter: View {
    let loadingMore: Bool
    let endReached: Bool

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        HStack {
            Spacer()
            if loadingMore {
                ProgressView()
            } else if endReached {
                Text(I18n.t("没有更多推荐了"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            Spacer()
        }
        .padding(.vertical, 16)
    }
}
