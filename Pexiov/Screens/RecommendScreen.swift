import SwiftUI
import PexiovCore

/// 首页推荐（对应原版 `RecommendScreen.kt`）：插画 / 漫画 / 小说三栏，都是按账号口味的推荐。
/// 登录后取 app-api 推荐；未登录提示去登录。下拉刷新 + 触底按 next_url 续页。
@MainActor
struct RecommendScreen: View {
    @ObservedObject var viewModel: RecommendViewModel
    let onOpenDetail: (Illust) -> Void
    let onOpenLogin: () -> Void
    var onOpenPixivision: (PixivisionItem) -> Void = { _ in }
    var onOpenNovel: (Novel) -> Void = { _ in }
    var onScrollOffset: (CGFloat) -> Void = { _ in }

    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var material = AppMaterialSettings.shared
    @StateObject private var selection = MultiSelectState()
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors

    private var tab: Int { viewModel.tab }

    private var shownItems: [Illust] { ContentFilter.visible(viewModel.items) }
    private var shownManga: [Illust] { ContentFilter.visible(viewModel.mangaItems) }
    /// 小说推荐保持上游口径：只过本地屏蔽，不额外按 R-18 开关筛推荐流。
    private var shownNovels: [Novel] {
        viewModel.novels.filter {
            !mutes.hidden(id: $0.id, userId: $0.userId, tags: $0.tags, novel: true)
        }
    }

    private var currentError: String? {
        switch tab {
        case 1: return viewModel.mangaError
        case 2: return viewModel.novelsError
        default: return viewModel.error
        }
    }

    private var currentLoading: Bool {
        switch tab {
        case 1: return viewModel.mangaLoading
        case 2: return viewModel.novelsLoading
        default: return viewModel.loading
        }
    }

    private var currentEmpty: Bool {
        switch tab {
        case 1: return shownManga.isEmpty
        case 2: return shownNovels.isEmpty
        default: return shownItems.isEmpty
        }
    }

    private var currentLoaded: Bool {
        switch tab {
        case 1: return viewModel.mangaLoaded
        case 2: return viewModel.novelsLoaded
        default: return viewModel.loaded
        }
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            content
        }
        #if DEBUG
        .task {
            if UserDefaults.standard.object(forKey: "pexiovRecommendTab") != nil {
                viewModel.selectTab(UserDefaults.standard.integer(forKey: "pexiovRecommendTab"))
            }
        }
        #endif
        .onChange(of: auth.isLoggedIn, initial: true) { _, loggedIn in
            if loggedIn {
                switch tab {
                case 1: viewModel.ensureMangaLoaded()
                case 2: viewModel.ensureNovelsLoaded()
                default: viewModel.ensureLoaded()
                }
            } else {
                viewModel.clear()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if !auth.isLoggedIn {
            VStack(spacing: 12) {
                Text(L10n.commonSignInToSeeYour)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurfaceVariant)
                FlatTextButton(text: L10n.commonSignIn) { onOpenLogin() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(20)
        } else {
            feed
        }
    }

    @ViewBuilder
    private func errorState(_ error: String) -> some View {
        VStack(spacing: 12) {
            Text(error)
                .font(.system(size: 14))
                .foregroundStyle(colors.onSurfaceVariant)
                .multilineTextAlignment(.center)
            FlatTextButton(text: L10n.commonRetry) {
                switch tab {
                case 1: viewModel.loadManga()
                case 2: viewModel.loadNovels()
                default: viewModel.load()
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    private var emptyText: String {
        switch tab {
        case 1: return L10n.commonNoMangaRecommendationsYetCheck
        case 2: return L10n.commonNoNovelRecommendationsYetCheck
        default: return L10n.commonNoRecommendationsYetCheckBack
        }
    }

    @ViewBuilder
    private var feed: some View {
        let columns = settings.gridColumns
        let topPadding = mainTopPadding(metrics)
        let bottomPadding = mainBottomPadding(metrics)
        let horizontal: CGFloat = 16
        let availWidth = max(1, metrics.contentWidth - horizontal * 2)

        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ScrollOffsetReporter()
                VStack(spacing: 10) {
                    NexioSegmentedControl(
                        options: [L10n.commonIllustration, L10n.commonManga, L10n.commonNovel],
                        selectedIndex: tab,
                        selectOnPress: true,
                        surfaceAlpha: material.segmentedGlassAlpha,
                        onSelect: { index in
                            viewModel.selectTab(index)
                        }
                    )

                    if tab == 0, !viewModel.pixivision.isEmpty {
                        PixivisionCarousel(
                            items: viewModel.pixivision,
                            width: availWidth,
                            onOpen: onOpenPixivision
                        )
                    }

                    if let error = currentError, currentEmpty {
                        errorState(error)
                    } else if currentEmpty && currentLoaded {
                        StateCard(text: emptyText)
                    } else if tab == 2 {
                        novelList
                    } else {
                        illustGrid(
                            items: tab == 0 ? shownItems : shownManga,
                            columns: columns,
                            availWidth: availWidth
                        )
                    }
                }
                .padding(.horizontal, horizontal)
                .padding(.top, topPadding)
                .padding(.bottom, bottomPadding)
            }
        }
        .trackScrollOffset { onScrollOffset($0) }
        .refreshable { await viewModel.refreshAsync() }
        .overlay {
            if tab != 2 {
                MultiSelectOverlay(
                    state: selection,
                    allItems: tab == 0 ? shownItems : shownManga,
                    favoriteTitle: L10n.commonBookmarks2,
                    onFavorite: { await MultiSelectActions.favorite($0) },
                    onDownload: { await MultiSelectActions.download($0) }
                )
            }
        }
        .onChange(of: tab) { _, _ in selection.cancel() }
    }

    @ViewBuilder
    private func illustGrid(items: [Illust], columns: Int, availWidth: CGFloat) -> some View {
        if columns <= 1 {
            LazyVStack(spacing: 10) {
                if currentLoading && items.isEmpty {
                    ForEach(0..<4, id: \.self) { _ in TileSkeleton() }
                } else {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, illust in
                        IllustCard(
                            illust: illust,
                            selectionMode: selection.editing,
                            isSelected: selection.selectedIds.contains(illust.id),
                            onLongPress: { selection.begin(illust) }
                        ) {
                            if selection.editing {
                                selection.toggle(illust)
                            } else {
                                onOpenDetail(illust)
                            }
                        }
                            .onAppear {
                                if index >= items.count - 3 { viewModel.loadMore() }
                            }
                    }
                    RecommendFooter(
                        loadingMore: currentLoadingMore,
                        endReached: currentEndReached
                    )
                }
            }
        } else {
            if currentLoading && items.isEmpty {
                SkeletonGrid(columns: columns)
            } else {
                MasonryGrid(
                    items: items,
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
                            onOpenDetail(illust)
                        }
                    }
                        .onAppear {
                            if let index = items.firstIndex(where: { $0.id == illust.id }),
                               index >= items.count - columns * 2 {
                                viewModel.loadMore()
                            }
                        }
                }
                RecommendFooter(
                    loadingMore: currentLoadingMore,
                    endReached: currentEndReached
                )
            }
        }
    }

    @ViewBuilder
    private var novelList: some View {
        LazyVStack(spacing: 10) {
            if currentLoading && shownNovels.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
            } else {
                ForEach(Array(shownNovels.enumerated()), id: \.element.id) { index, novel in
                    NovelCard(novel: novel) { onOpenNovel(novel) }
                        .onAppear {
                            if index >= shownNovels.count - 3 { viewModel.loadMore() }
                        }
                }
                RecommendFooter(
                    loadingMore: currentLoadingMore,
                    endReached: currentEndReached
                )
            }
        }
    }

    private var currentLoadingMore: Bool {
        switch tab {
        case 1: return viewModel.mangaLoadingMore
        case 2: return viewModel.novelsLoadingMore
        default: return viewModel.loadingMore
        }
    }

    private var currentEndReached: Bool {
        switch tab {
        case 1: return viewModel.mangaEndReached
        case 2: return viewModel.novelsEndReached
        default: return viewModel.endReached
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
                Text(L10n.commonNoMoreRecommendations)
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            Spacer()
        }
        .padding(.vertical, 16)
    }
}
