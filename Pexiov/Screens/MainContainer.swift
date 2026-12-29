import SwiftUI
import PexiovCore

/// 主界面：五个 tab（推荐 / 排行 / 动态 / 星标 / 我的）、顶栏、底栏 / 侧栏。
/// 手机上用水平翻页 TabView（左右滑动切页 + 底栏拖动/点击共用 tab）；
/// 宽屏（iPad）走左侧导航栏 + 顶栏避让。
@MainActor
struct MainContainer: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var navState = TabletNavState.shared
    @ObservedObject private var multiSelectChrome = MultiSelectChrome.shared

    // 默认落在启动页偏好（未设置则推荐）；UI 自动化可通过启动参数 `-pexiovInitialTab 1` 直达指定 tab。
    @State private var tab: Int
    @State private var pagerSelection: Int?
    @State private var pagerProgress: CGFloat
    @State private var programmaticPaging = false
    @State private var dateSheetOpen = false
    @State private var scrollStore = TabScrollStore()
    @StateObject private var recommendVM = RecommendViewModel()
    @StateObject private var rankingVM = RankingViewModel()
    @StateObject private var feedVM = FeedViewModel()

    private var titles: [String] {
        [L10n.commonForYou, L10n.commonRanking, L10n.commonFeed, L10n.commonSaved, L10n.commonProfile]
    }

    init() {
        let defaults = UserDefaults.standard
        let start: Int
        if defaults.object(forKey: "pexiovInitialTab") != nil {
            start = min(max(defaults.integer(forKey: "pexiovInitialTab"), 0), 4)
        } else {
            start = SettingsStore.shared.startTab.index
        }
        _tab = State(initialValue: start)
        _pagerSelection = State(initialValue: start)
        _pagerProgress = State(initialValue: CGFloat(start))
    }

    private var isWide: Bool { metrics.isWide }
    private var railWidth: CGFloat {
        isWide ? TabletNavMetrics.totalWidth(screenWidth: metrics.width, sideExpanded: navState.expanded, isPortrait: metrics.isPortrait) : 0
    }
    private var tabTitle: String {
        titles[min(max(tab, 0), titles.count - 1)]
    }

    var body: some View {
        let rail = railWidth
        let activeMetrics = metrics.withLeadingInset(rail)
        let ignoredEdges: Edge.Set = isWide ? Edge.Set() : [.top, .bottom]
        ZStack(alignment: .topLeading) {
            colors.pageBackground.ignoresSafeArea()

            // 内容（宽屏左侧让给侧栏）
            Group {
                if isWide {
                    content(for: tab)
                        .padding(.leading, rail)
                } else {
                    // 自绘水平分页：替代系统 TabView(.page) —— 后者会把页内容裁在底部安全区之上，
                    // 导致底栏（Dock）下方露出一条空白；这里让页面铺满整屏，内容可滑到底栏和手势条后方。
                    GeometryReader { pagerGeo in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 0) {
                                RecommendScreen(
                                    viewModel: recommendVM,
                                    onOpenDetail: { router.pushDetail($0, sourceContext: ZoomContext.recommend) },
                                    onOpenLogin: { router.push(.login) },
                                    onOpenPixivision: { router.push(.pixivision($0)) },
                                    onOpenNovel: { router.push(.novel($0)) },
                                    onScrollOffset: { scrollStore.update(offset: $0, for: 0) }
                                )
                                .frame(width: pagerGeo.size.width, height: pagerGeo.size.height)
                                .environment(\.pexiovZoomContext, ZoomContext.recommend)
                                .background(PagerOffsetReporter(pageWidth: pagerGeo.size.width))
                                .id(0)

                                RankingScreen(
                                    viewModel: rankingVM,
                                    onOpenDetail: { router.pushDetail($0, sourceContext: ZoomContext.ranking) },
                                    onDateSheetVisibilityChange: { dateSheetOpen = $0 },
                                    onOpenTag: { openTag($0) },
                                    onScrollOffset: { scrollStore.update(offset: $0, for: 1) }
                                )
                                .frame(width: pagerGeo.size.width, height: pagerGeo.size.height)
                                .environment(\.pexiovZoomContext, ZoomContext.ranking)
                                .id(1)

                                FeedScreen(
                                    viewModel: feedVM,
                                    onOpenDetail: { router.pushDetail($0, sourceContext: ZoomContext.feed) },
                                    onOpenUser: { router.push(.user($0)) },
                                    onOpenNovel: { router.push(.novel($0)) },
                                    onOpenSeries: { router.push(.series($0)) },
                                    onOpenLogin: { router.push(.login) },
                                    onScrollOffset: { scrollStore.update(offset: $0, for: 2) }
                                )
                                .frame(width: pagerGeo.size.width, height: pagerGeo.size.height)
                                .environment(\.pexiovZoomContext, ZoomContext.feed)
                                .id(2)

                                FavoritesScreen(
                                    onOpenDetail: { router.pushDetail($0, sourceContext: ZoomContext.favorites) },
                                    onOpenPrivateDetail: {
                                        router.pushDetail($0, sourceContext: ZoomContext.favorites, recordHistory: false)
                                    },
                                    onOpenNovel: { router.push(.novel($0)) },
                                    onOpenLogin: { router.push(.login) },
                                    onScrollOffset: { scrollStore.update(offset: $0, for: 3) }
                                )
                                .frame(width: pagerGeo.size.width, height: pagerGeo.size.height)
                                .environment(\.pexiovZoomContext, ZoomContext.favorites)
                                .id(3)

                                SettingsScreen(
                                    onOpenAbout: { router.push(.about) },
                                    onLogin: { router.push(.login) },
                                    onOpenMutes: { router.push(.mutes) },
                                    onOpenHistory: { router.push(.history) },
                                    onOpenSeriesShelf: { router.push(.seriesShelf) },
                                    onOpenCollections: { router.push(.collections) },
                                    onOpenFollowing: { router.push(.following) },
                                    onOpenAccount: { router.push(.account) },
                                    onOpenTokenLogin: { router.push(.tokenLogin) },
                                    onOpenDownloads: { router.push(.downloads) },
                                    onOpenSettings: { router.push(.settings) },
                                    onOpenFeatureLog: { router.push(.featureLog) },
                                    onOpenFanbox: { router.push(.fanboxHome) },
                                    onScrollOffset: { scrollStore.update(offset: $0, for: 4) }
                                )
                                .frame(width: pagerGeo.size.width, height: pagerGeo.size.height)
                                .id(4)
                            }
                            .scrollTargetLayout()
                        }
                        .trackPagerProgress(pageWidth: pagerGeo.size.width, maxProgress: 4) { progress in
                            pagerProgress = progress
                        }
                        .scrollTargetBehavior(.paging)
                        .scrollPosition(id: $pagerSelection)
                        .scrollIndicators(.hidden)
                        .scrollDisabled(multiSelectChrome.editing)
                        .task {
                            // 初始 tab 非 0（调试启动参数直达）时，scrollPosition 的初值不会自动滚到位，先清空再置目标。
                            guard tab != 0 else { return }
                            await Task.yield()
                            let target = tab
                            pagerSelection = nil
                            try? await Task.sleep(nanoseconds: 20_000_000)
                            var transaction = Transaction()
                            transaction.disablesAnimations = true
                            withTransaction(transaction) {
                                pagerSelection = target
                            }
                        }
                    }
                    .ignoresSafeArea(.container, edges: [.top, .bottom])
                }
            }
            .environment(\.pexMetrics, activeMetrics)

            // 顶栏
            if isWide {
                WideTopBar(
                    title: tabTitle,
                    showSearch: tab == 0 || tab == 1 || tab == 2,
                    onSearch: { router.push(.search) }
                )
                .environment(\.pexMetrics, activeMetrics)
            } else {
                MainTopBarHost(
                    store: scrollStore,
                    tab: tab,
                    title: tabTitle,
                    showSearch: tab == 0 || tab == 1 || tab == 2,
                    onSearch: { router.push(.search) }
                )
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }

            // 底栏（日期弹层打开或多选编辑期间暂避；宽屏走侧栏）
            if !isWide && !dateSheetOpen && !multiSelectChrome.editing {
                PexiovBottomBar(
                    selectedIndex: tab,
                    livePagerProgress: programmaticPaging ? nil : pagerProgress,
                    onSelect: { newTab in selectTabFromDock(newTab) }
                )
                .padding(.bottom, metrics.safeBottom + PexiovLayout.bottomBarBottomGap)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }

            // 平板侧栏
            if isWide {
                PexiovNavigationRail(
                    selectedTab: tab,
                    onSelect: { newTab in tab = newTab }
                )
                .padding(.vertical, 12)
            }
        }
        .ignoresSafeArea(.container, edges: ignoredEdges)
        .onChange(of: pagerSelection) { _, newValue in
            if !isWide, !programmaticPaging, let newValue, newValue != tab {
                tab = newValue
                Haptics.shared.select()
            }
        }
    }

    @ViewBuilder
    private func content(for tab: Int) -> some View {
        switch tab {
        case 0:
            RecommendScreen(
                viewModel: recommendVM,
                onOpenDetail: { router.pushDetail($0, sourceContext: ZoomContext.recommend) },
                onOpenLogin: { router.push(.login) },
                onOpenPixivision: { router.push(.pixivision($0)) },
                onOpenNovel: { router.push(.novel($0)) },
                onScrollOffset: { scrollStore.update(offset: $0, for: 0) }
            )
            .environment(\.pexiovZoomContext, ZoomContext.recommend)
        case 1:
            RankingScreen(
                viewModel: rankingVM,
                onOpenDetail: { router.pushDetail($0, sourceContext: ZoomContext.ranking) },
                onDateSheetVisibilityChange: { dateSheetOpen = $0 },
                onOpenTag: { openTag($0) },
                onScrollOffset: { scrollStore.update(offset: $0, for: 1) }
            )
            .environment(\.pexiovZoomContext, ZoomContext.ranking)
        case 2:
            FeedScreen(
                viewModel: feedVM,
                onOpenDetail: { router.pushDetail($0, sourceContext: ZoomContext.feed) },
                onOpenUser: { router.push(.user($0)) },
                onOpenNovel: { router.push(.novel($0)) },
                onOpenSeries: { router.push(.series($0)) },
                onOpenLogin: { router.push(.login) },
                onScrollOffset: { scrollStore.update(offset: $0, for: 2) }
            )
            .environment(\.pexiovZoomContext, ZoomContext.feed)
        case 3:
            FavoritesScreen(
                onOpenDetail: { router.pushDetail($0, sourceContext: ZoomContext.favorites) },
                onOpenPrivateDetail: {
                    router.pushDetail($0, sourceContext: ZoomContext.favorites, recordHistory: false)
                },
                onOpenNovel: { router.push(.novel($0)) },
                onOpenLogin: { router.push(.login) },
                onScrollOffset: { scrollStore.update(offset: $0, for: 3) }
            )
            .environment(\.pexiovZoomContext, ZoomContext.favorites)
        default:
            SettingsScreen(
                onOpenAbout: { router.push(.about) },
                onLogin: { router.push(.login) },
                onOpenMutes: { router.push(.mutes) },
                onOpenHistory: { router.push(.history) },
                onOpenSeriesShelf: { router.push(.seriesShelf) },
                onOpenCollections: { router.push(.collections) },
                onOpenFollowing: { router.push(.following) },
                onOpenAccount: { router.push(.account) },
                onOpenTokenLogin: { router.push(.tokenLogin) },
                onOpenDownloads: { router.push(.downloads) },
                onOpenSettings: { router.push(.settings) },
                onOpenFeatureLog: { router.push(.featureLog) },
                onOpenFanbox: { router.push(.fanboxHome) },
                onScrollOffset: { scrollStore.update(offset: $0, for: 4) }
            )
        }
    }

    /// 底栏点按 / 拖动落位：页面与滑块共用同一 snappy 动画落位。
    private func selectTabFromDock(_ newTab: Int) {
        guard newTab != tab else { return }
        tab = newTab
        programmaticPaging = true
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .snappy(duration: 0.34, extraBounce: 0.04)) {
            pagerSelection = newTab
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            programmaticPaging = false
        }
    }

    /// 排行页热门标签 → 搜索页按热度搜（对应原版 onOpenTag）。
    private func openTag(_ tag: String) {
        SearchSession.shared.pendingQuery = tag
        SearchSession.shared.searchType = 0
        SettingsStore.shared.updateSearchSort(0)
        router.push(.search)
    }
}
