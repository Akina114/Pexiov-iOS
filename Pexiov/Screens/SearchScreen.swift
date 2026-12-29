import SwiftUI
import PexiovCore

/// 搜索页（对应原版 `SearchScreen.kt`）：
/// 作品 / 画师 / 小说；热度 / 最新 / 最早排序；筛选面板（时间范围 + 最低收藏数 + 最低浏览量）；标签墙 + 搜索历史；PID 直开详情。
@MainActor
struct SearchScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var session = SearchSession.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var history = SearchHistory.shared
    @ObservedObject private var material = AppMaterialSettings.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var tagFavorites = TagFavorites.shared
    @StateObject private var selection = MultiSelectState()

    @State private var loading = false
    @State private var loadingMore = false
    @State private var searchGeneration: UInt64 = 0
    @State private var loadMoreTask: Task<Void, Never>?
    @State private var showFilter = false
    @State private var filterClosing = false
    @State private var expandedFilterGroup: FilterMenuGroup?
    @State private var filterButtonFrame: CGRect = .zero
    @State private var filterDismissTask: Task<Void, Never>?
    @State private var tags: [RecommendedTag] = []
    @State private var novelTags: [RecommendedTag] = []
    @State private var tagsLoading = true
    @State private var novelTagsLoading = true
    @State private var tagFillTask: Task<Void, Never>?
    @State private var novelTagFillTask: Task<Void, Never>?
    @State private var recommendedUsers: [PixivUser] = []
    @State private var recommendedUsersLoading = false
    @State private var recommendedUsersLoaded = false
    @State private var recommendedUsersEnd = false
    @State private var recommendedUsersNext: String?
    @State private var recommendedUsersTask: Task<Void, Never>?
    @State private var recommendedUsersGeneration: UInt64 = 0
    @State private var didConsumePending = false
    @State private var searchTask: Task<Void, Never>?
    @State private var searchFieldFrame: CGRect = .zero
    @State private var suggestionItems: [SuggestedTag] = []
    @State private var suggestionWord = ""
    @State private var suggestionRemoteFailed = false
    @State private var suggestionTask: Task<Void, Never>?
    @State private var tagInfo: TagInfo?
    @State private var tagInfoTask: Task<Void, Never>?
    @FocusState private var searchFocused: Bool

    private let repository = PixivRepository.shared

    private let fallbackTagNames = [
        "初音ミク", "オリジナル", "ブルーアーカイブ", "原神",
        "Fate/GrandOrder", "女の子", "風景", "東方Project",
    ]

    private var onlyR18Active: Bool {
        auth.isLoggedIn && settings.onlyR18
    }

    private var activeFilters: Int {
        guard session.searchType != 1 else { return 0 }
        var count = settings.searchPeriod != SearchPeriod.all ? 1 : 0
        if onlyR18Active { count += 1 }
        if session.searchType == 0 && auth.isLoggedIn {
            if settings.minBookmarks > 0 { count += 1 }
            if settings.minViews > 0 { count += 1 }
        }
        return count
    }

    /// 列表实际展示的结果：统一过 R-18 / R-18G / AI / 本地屏蔽过滤。
    private var shownResults: [Illust] {
        let visible = ContentFilter.visible(session.results)
        guard onlyR18Active else { return visible }
        return visible.filter { ContentFilter.rating(of: $0) >= 1 }
    }

    private var shownNovels: [Novel] {
        session.novels.filter { novel in
            guard ContentFilter.visible(novel) else { return false }
            return !onlyR18Active || ContentFilter.rating(of: novel) >= 1
        }
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                ZStack {
                    contentArea
                        .id(contentPhase)
                        .transition(.opacity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeOut(duration: 0.2), value: contentPhase)
            }
        }
        .overlay {
            tagSuggestionOverlay
        }
        .overlay {
            filterOverlay
        }
        .overlay {
            if session.searchType == 0 {
                MultiSelectOverlay(
                    state: selection,
                    allItems: shownResults,
                    favoriteTitle: L10n.commonBookmarks2,
                    onFavorite: { await MultiSelectActions.favorite($0) },
                    onDownload: { await MultiSelectActions.download($0) },
                    bottomInset: 20
                )
            }
        }
        .onPreferenceChange(FilterButtonFrameKey.self) { frame in
            filterButtonFrame = frame
        }
        .onPreferenceChange(SearchFieldFrameKey.self) { frame in
            searchFieldFrame = frame
        }
        .onChange(of: session.query) { _, _ in
            scheduleSuggestions()
        }
        .onChange(of: searchFocused) { _, focused in
            if focused {
                scheduleSuggestions()
            } else {
                clearSuggestions()
            }
        }
        .onChange(of: session.searchType) { _, _ in
            selection.cancel()
            scheduleSuggestions()
        }
        .onDisappear {
            cancelAllTasks()
        }
        .environment(\.pexiovZoomContext, ZoomContext.search)
        .task(id: "\(auth.isLoggedIn)-\(session.searchType)") {
            await loadTags()
        }
        .task(id: "\(auth.isLoggedIn)-\(session.searchType)-\(session.searched)") {
            if session.searchType == 1, !session.searched, auth.isLoggedIn {
                ensureRecommendedUsers()
            } else if session.searchType != 1 || !auth.isLoggedIn {
                recommendedUsersGeneration &+= 1
                recommendedUsersTask?.cancel()
                recommendedUsersTask = nil
                recommendedUsers = []
                recommendedUsersLoading = false
                recommendedUsersLoaded = false
                recommendedUsersEnd = false
                recommendedUsersNext = nil
            }
            if !session.searched {
                if session.searchType == 2 {
                    scheduleNovelTagCoverFill()
                } else {
                    scheduleTagCoverFill()
                }
            }
        }
        #if DEBUG
        .task {
            if UserDefaults.standard.object(forKey: "pexiovSearchType") != nil {
                session.searchType = min(max(UserDefaults.standard.integer(forKey: "pexiovSearchType"), 0), 2)
            }
        }
        #endif
        .task {
            if !didConsumePending {
                didConsumePending = true
                if let pending = session.pendingQuery {
                    session.pendingQuery = nil
                    session.query = pending
                    doSearch(pending)
                }
            }
            #if DEBUG
            if let debugQuery = UserDefaults.standard.string(forKey: "pexiovSearchQuery"), !debugQuery.isEmpty {
                session.query = debugQuery
                doSearch(debugQuery)
            }
            #endif
        }
    }

    /// 内容阶段（loading / error / 标签墙 / 画师 / 小说 / 空结果 / 结果列表）：切换时 0.2s 交叉淡入。
    private var contentPhase: String {
        if loading { return "loading" }
        if session.error != nil { return "error" }
        if session.searchType == 1 && !session.searched && auth.isLoggedIn {
            return recommendedUsers.isEmpty ? "rec-users-empty" : "rec-users"
        }
        if !session.searched {
            return currentTagsLoading && wallTags.isEmpty ? "tags-loading" : "tags"
        }
        if session.searchType == 1 && auth.isLoggedIn { return session.users.isEmpty ? "users-empty" : "users" }
        if session.searchType == 2 { return shownNovels.isEmpty ? "novels-empty" : "novels" }
        return shownResults.isEmpty ? "results-empty" : "results"
    }

    // MARK: - 顶栏（搜索框 + 类型 + 排序 / 筛选）

    @ViewBuilder
    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    closeFilterMenu()
                    router.pop()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: 40, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(colors.onSurfaceVariant)
                    TextField(L10n.searchKeywordTagPidArtistName, text: $session.query)
                        .font(.system(size: 16))
                        .foregroundStyle(colors.onSurface)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .focused($searchFocused)
                        .onSubmit {
                            doSearch(session.query)
                        }
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .glassCapsule()
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(key: SearchFieldFrameKey.self, value: proxy.frame(in: .global))
                    }
                )

                Button {
                    closeFilterMenu()
                    selection.cancel()
                    session.query = ""
                    session.resetResults()
                    searchFocused = false
                    Haptics.shared.impact(.light)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: 42, height: 42)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .pexiovGlass(Circle())
                .accessibilityLabel(L10n.commonClear)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            HStack(spacing: 8) {
                NexioSegmentedControl(
                    options: [L10n.feedIllustManga, L10n.commonNovel, L10n.searchUsers],
                    selectedIndex: session.searchType == 0 ? 0 : (session.searchType == 2 ? 1 : 2),
                    selectOnPress: true,
                    surfaceAlpha: material.segmentedGlassAlpha,
                    onSelect: { index in
                        let target = index == 0 ? 0 : (index == 1 ? 2 : 1)
                        if target != session.searchType {
                            closeFilterMenu()
                            session.searchType = target
                            if session.searched && !session.lastQuery.isEmpty {
                                doSearch(session.lastQuery)
                            } else {
                                session.resetResults()
                            }
                        }
                    }
                )
                if session.searchType == 0 || session.searchType == 2 {
                    filterButton
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
        .padding(.bottom, 2)
    }

    /// 右上角筛选入口（玻璃圆钮）：有生效筛选项时显示数字角标。
    private var filterButton: some View {
        Button {
            searchFocused = false
            Haptics.shared.impact(.light)
            if showFilter {
                closeFilterMenu()
            } else {
                filterDismissTask?.cancel()
                expandedFilterGroup = nil
                withAnimation(.spring(response: 0.46, dampingFraction: 0.76)) {
                    filterClosing = false
                    showFilter = true
                }
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(showFilter ? colors.primary : colors.onSurface)
                    .frame(width: 42, height: 42)
                if activeFilters > 0 {
                    Text("\(activeFilters)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(colors.onPrimary)
                        .frame(minWidth: 15, minHeight: 15)
                        .background(Capsule().fill(colors.primary))
                        .offset(x: 1, y: -1)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .liquidGlass(Circle(), interactive: true)
        .scaleEffect(showFilter ? 0.94 : 1)
        .animation(.spring(response: 0.46, dampingFraction: 0.76), value: showFilter)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: FilterButtonFrameKey.self, value: proxy.frame(in: .global))
            }
        )
        .accessibilityLabel(activeFilters > 0 ? L10n.searchFilterActive(String(describing: activeFilters)) : L10n.searchFilter)
    }

    /// 筛选浮层：锚定在筛选按钮下方右侧。展开 / 收起从按钮位置弹簧缩放弹出（类似设置里的系统菜单动画），
    /// 点菜单外区域关闭。
    private var filterOverlay: some View {
        GeometryReader { geo in
            let width = min(300, geo.size.width - 24)
            let anchor = filterButtonFrame == .zero
                ? CGRect(x: geo.size.width - 58, y: 120, width: 42, height: 42)
                : filterButtonFrame
            let x = min(max(12, anchor.maxX - width), geo.size.width - width - 12)
            let targetY = min(max(anchor.maxY + 8, 12), geo.size.height - 160)
            let available = max(160, geo.size.height - targetY - 16)
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .contentShape(Rectangle())
                    .opacity(showFilter ? 1 : 0)
                    .onTapGesture {
                        if expandedFilterGroup != nil {
                            // 只收二级：动画由 SearchFilterMenu 内部统一驱动。
                            expandedFilterGroup = nil
                        } else {
                            closeFilterMenu()
                        }
                    }
                SearchFilterMenu(
                    sort: settings.searchSort,
                    minBookmarks: settings.minBookmarks,
                    minViews: settings.minViews,
                    period: settings.searchPeriod,
                    onlyR18: settings.onlyR18,
                    isLoggedIn: auth.isLoggedIn,
                    isNovel: session.searchType == 2,
                    availableHeight: available,
                    expanded: $expandedFilterGroup,
                    onSort: { value in
                        applyFilterChange { settings.updateSearchSort(value) }
                    },
                    onMinBookmarks: { value in
                        applyFilterChange { settings.updateMinBookmarks(value) }
                    },
                    onMinViews: { value in
                        applyFilterChange { settings.updateMinViews(value) }
                    },
                    onPeriod: { value in
                        applyFilterChange { settings.updateSearchPeriod(value) }
                    },
                    onOnlyR18: { value in
                        applyFilterChange { settings.updateOnlyR18(value) }
                    },
                    onRefresh: {
                        refreshResults()
                    }
                )
                .frame(width: width)
                // 弹出起点收在筛选按钮中心，向右上角锚点弹性放大 + 下滑落到按钮下方；
                // 收起只轻微缩到 0.93 并快速淡出，避免大幅缩水显得生硬。
                .scaleEffect(showFilter ? 1 : (filterClosing ? 0.93 : 0.74), anchor: .topTrailing)
                .opacity(showFilter ? 1 : 0)
                .offset(x: x, y: showFilter ? targetY : (filterClosing ? targetY + 4 : anchor.midY - 1))
                .allowsHitTesting(showFilter)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(showFilter)
    }

    /// 关闭筛选浮层（同时收掉可能展开的二级菜单）。
    private func closeFilterMenu() {
        guard showFilter || expandedFilterGroup != nil else { return }
        // 二级收起动画由 SearchFilterMenu 自己驱动，避免被外层的关闭 transaction 覆盖。
        expandedFilterGroup = nil
        withAnimation(.easeInOut(duration: 0.18)) {
            filterClosing = true
            showFilter = false
        }
        filterDismissTask?.cancel()
        filterDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            filterClosing = false
        }
    }

    /// 点选筛选项立即生效：写设置、关菜单、重搜当前关键词。
    private func applyFilterChange(_ change: () -> Void) {
        selection.cancel()
        closeFilterMenu()
        change()
        if session.searched && !session.lastQuery.isEmpty {
            doSearch(session.lastQuery)
        }
    }

    /// 刷新当前结果：搜过就重搜，没搜过就重拉标签墙。
    private func refreshResults() {
        closeFilterMenu()
        if session.searched && !session.lastQuery.isEmpty {
            doSearch(session.lastQuery)
        } else {
            Task { await loadTags() }
        }
    }

    // MARK: - 内容区

    @ViewBuilder
    private var contentArea: some View {
        if loading {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = session.error {
            VStack(spacing: 12) {
                StateCard(text: error)
                FlatTextButton(text: L10n.rankingTryAgain) {
                    let retry = session.lastQuery.isEmpty ? session.query : session.lastQuery
                    if !retry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        doSearch(retry)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if session.searchType == 1 && !session.searched && auth.isLoggedIn {
            recommendedUsersList
        } else if !session.searched && currentTagsLoading && wallTags.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !session.searched {
            TagWall(
                tags: wallTags.filter { !mutes.hiddenTag($0.tag) },
                availableWidth: metrics.contentWidth - 24,
                onPickTag: { tag in
                    searchFocused = false
                    session.query = tag
                    doSearch(tag)
                },
                onPickFavoriteTag: { tag in
                    searchFocused = false
                    searchWithTag(tag)
                }
            )
        } else if session.searchType == 1 && auth.isLoggedIn {
            let shownUsers = session.users.filter { !mutes.hiddenUser($0.userId) }
            if shownUsers.isEmpty {
                ScrollView(showsIndicators: false) {
                    StateCard(text: session.users.isEmpty ? L10n.searchNoMatchingArtists : L10n.searchMatchingArtistsAreMutedOn)
                        .padding(16)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(shownUsers) { user in
                            UserPreviewCard(user: user) { router.push(.user($0)) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
        } else if session.searchType == 2 {
            if shownNovels.isEmpty {
                ScrollView(showsIndicators: false) {
                    StateCard(text: session.novels.isEmpty
                        ? L10n.searchNoMatchingNovels
                        : L10n.searchYourSettingsHideAllWorks)
                        .padding(16)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(Array(shownNovels.enumerated()), id: \.element.id) { index, novel in
                            NovelCard(novel: novel) {
                                router.push(.novel(novel))
                            }
                            .onAppear {
                                if index >= shownNovels.count - 3 { loadMore() }
                            }
                        }
                        if loadingMore {
                            ProgressView().padding(16)
                        } else if !session.endReached {
                            FlatTextButton(text: L10n.commonLoadMore) {
                                loadMore()
                            }
                            .padding(.vertical, 8)
                        } else {
                            Text(novelEndText)
                                .font(.system(size: 10.5))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
        } else if shownResults.isEmpty {
            VStack(spacing: 10) {
                if let info = tagInfo, info.hasPixpedia, !mutes.hiddenTag(info.tag) {
                    TagInfoCard(
                        info: info,
                        isFavorite: tagFavorites.contains(info.tag),
                        onToggleFavorite: { tagFavorites.toggle(info.tag) },
                        onPickTag: pickRelatedTag
                    )
                }
                StateCard(text: emptyResultText)
                if !session.endReached {
                    FlatTextButton(text: loadingMore ? L10n.searchSearchingFurther : L10n.searchSearchFurther) {
                        loadMore()
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onAppear {
                // 整页被内容过滤/屏蔽滤空时继续往后翻，避免停在空白页。
                if !session.results.isEmpty && !session.endReached && !loadingMore {
                    loadMore()
                }
            }
        } else {
            resultsList
        }
    }

    private var emptyResultText: String {
        if !session.results.isEmpty {
            return L10n.searchYourSettingsHideAllWorks
        }
        if auth.isLoggedIn && (settings.minBookmarks > 0 || settings.minViews > 0) {
            return settings.searchSort != 0
                ? L10n.searchFewWorksMeetThisThreshold
                : L10n.searchNoWorksMatchTheFilters
        }
        if settings.searchPeriod != SearchPeriod.all {
            return L10n.searchNoWorksFoundInThe
        }
        return L10n.searchNoMatchingWorks
    }

    private var endText: String {
        if onlyR18Active {
            if settings.searchSort == 1 { return L10n.searchReachedTheEndWithR }
            if settings.searchSort == 2 { return L10n.searchReachedTheEndWithR2 }
            return L10n.searchReachedTheEndOfWeb
        }
        switch settings.searchSort {
        case 1: return L10n.searchReachedTheEndNewestFirst
        case 2: return L10n.searchReachedTheEndOldestFirst
        default: break
        }
        if !auth.isLoggedIn { return L10n.searchEndOfList }
        if auth.isPremium { return L10n.searchAllPopularResultsLoaded }
        return L10n.searchTop30PopularResultsLoaded
    }

    private var novelEndText: String {
        if onlyR18Active {
            if settings.searchSort == 1 { return L10n.searchReachedTheEndWithR }
            if settings.searchSort == 2 { return L10n.searchReachedTheEndWithR2 }
            return L10n.searchReachedTheEndOfWeb
        }
        switch settings.searchSort {
        case 1: return L10n.searchReachedTheEndNewestFirst
        case 2: return L10n.searchReachedTheEndOldestFirst
        default: break
        }
        if auth.isLoggedIn && !auth.isPremium && settings.searchSort == 0 {
            return L10n.searchTop30PopularResultsLoaded
        }
        return L10n.searchEndOfList
    }

    @ViewBuilder
    private var resultsList: some View {
        let items = shownResults
        let columns = min(max(settings.gridColumns, 1), 5)
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 10) {
                if let info = tagInfo, info.hasPixpedia, !mutes.hiddenTag(info.tag) {
                    TagInfoCard(
                        info: info,
                        isFavorite: tagFavorites.contains(info.tag),
                        onToggleFavorite: { tagFavorites.toggle(info.tag) },
                        onPickTag: pickRelatedTag
                    )
                }
                if columns <= 1 {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, illust in
                        IllustCard(
                            illust: illust,
                            showRank: false,
                            showBookmarks: true,
                            selectionMode: selection.editing,
                            isSelected: selection.selectedIds.contains(illust.id),
                            onLongPress: { selection.begin(illust) }
                        ) {
                            if selection.editing {
                                selection.toggle(illust)
                            } else {
                                router.pushDetail(illust, sourceContext: ZoomContext.search)
                            }
                        }
                        .onAppear {
                            if index >= items.count - 3 {
                                loadMore()
                            }
                        }
                    }
                } else {
                    // 多列：跟排行页同一套瀑布流，格子高度按作品原始比例（对应原版 StaggeredGrid + IllustTile）
                    MasonryGrid(
                        items: items,
                        columns: columns,
                        availableWidth: max(1, metrics.contentWidth - 32),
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
                                router.pushDetail(illust, sourceContext: ZoomContext.search)
                            }
                        }
                        .onAppear {
                            guard let index = items.firstIndex(where: { $0.id == illust.id }) else { return }
                            if index >= items.count - max(3, columns * 2) {
                                loadMore()
                            }
                        }
                    }
                }
                if loadingMore {
                    ProgressView()
                        .padding(16)
                } else if !session.endReached {
                    FlatTextButton(text: L10n.commonLoadMore) {
                        loadMore()
                    }
                    .padding(.vertical, 8)
                } else {
                    Text(endText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
    }

    // MARK: - 数据

    private var wallTags: [RecommendedTag] {
        session.searchType == 2 ? novelTags : tags
    }

    private var currentTagsLoading: Bool {
        session.searchType == 2 ? novelTagsLoading : tagsLoading
    }

    private func loadTags() async {
        tagFillTask?.cancel()
        novelTagFillTask?.cancel()
        if session.searchType == 2 {
            await loadNovelTags()
        } else {
            await loadIllustTags()
        }
    }

    private func loadIllustTags() async {
        tagsLoading = true
        // 先用固定种子立即出标签墙，再在后台换成 trending 结果；避免首屏空等热门接口。
        let seeds = fallbackTagNames.map { RecommendedTag(tag: $0, thumbUrl: "", bookmarkCount: 0) }
        tags = seeds
        tagsLoading = false
        let loaded: [RecommendedTag]
        if auth.isLoggedIn {
            loaded = await repository.recommendedTags(limit: 8)
        } else {
            loaded = await repository.fallbackTags(limit: 8)
        }
        guard !Task.isCancelled else { return }
        tags = loaded.isEmpty ? seeds : loaded
        if !session.searched { scheduleTagCoverFill() }
    }

    private func loadNovelTags() async {
        novelTagsLoading = true
        let seeds = ["オリジナル小説", "短編", "恋愛", "異世界", "ファンタジー", "日常", "猫", "百合"]
            .map { RecommendedTag(tag: $0, thumbUrl: "", bookmarkCount: 0) }
        novelTags = seeds
        novelTagsLoading = false
        let loaded: [RecommendedTag]
        if auth.isLoggedIn {
            loaded = await repository.recommendedTags(limit: 8, novel: true)
        } else {
            loaded = await repository.fallbackTags(limit: 8, novel: true)
        }
        guard !Task.isCancelled else { return }
        novelTags = loaded.isEmpty ? seeds : loaded
        if !session.searched { scheduleNovelTagCoverFill() }
    }

    private func scheduleNovelTagCoverFill() {
        novelTagFillTask?.cancel()
        guard novelTags.contains(where: { $0.thumbUrl.isEmpty }) else { return }
        novelTagFillTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            await fillTagCoversProgressively(novel: true)
        }
    }

    @ViewBuilder
    private var recommendedUsersList: some View {
        let shown = recommendedUsers.filter { !mutes.hiddenUser($0.userId) }
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.searchRecommendedUsers)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                    Text(L10n.searchPickedForYourTasteTap)
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
                .padding(.bottom, 2)

                if recommendedUsersLoading && shown.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                } else if shown.isEmpty && recommendedUsersLoaded {
                    StateCard(text: L10n.searchNoRecommendedUsersYetCheck)
                } else {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, user in
                        UserPreviewCard(user: user) { router.push(.user($0)) }
                            .onAppear {
                                if index >= shown.count - 3 {
                                    loadMoreRecommendedUsers()
                                }
                            }
                    }
                    if recommendedUsersLoading {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 14)
                    } else if recommendedUsersEnd {
                        Text(L10n.searchAllRecommendedUsersAreHere)
                            .font(.system(size: 10.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    } else {
                        Text(L10n.searchScrollUpForMoreRecommended)
                            .font(.system(size: 10.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .onAppear { loadMoreRecommendedUsers() }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .refreshable {
            await loadRecommendedUsers(reset: true)
        }
    }

    private func ensureRecommendedUsers() {
        guard auth.isLoggedIn, !recommendedUsersLoading, !recommendedUsersLoaded else { return }
        Task { await loadRecommendedUsers(reset: true) }
    }

    private func loadMoreRecommendedUsers() {
        guard auth.isLoggedIn, !recommendedUsersLoading, recommendedUsersLoaded,
              !recommendedUsersEnd, recommendedUsersNext != nil else { return }
        Task { await loadRecommendedUsers(reset: false) }
    }

    private func cancelAllTasks() {
        searchGeneration &+= 1
        recommendedUsersGeneration &+= 1
        searchTask?.cancel()
        searchTask = nil
        loadMoreTask?.cancel()
        loadMoreTask = nil
        tagFillTask?.cancel()
        tagFillTask = nil
        novelTagFillTask?.cancel()
        novelTagFillTask = nil
        recommendedUsersTask?.cancel()
        recommendedUsersTask = nil
        suggestionTask?.cancel()
        suggestionTask = nil
        tagInfoTask?.cancel()
        tagInfoTask = nil
        filterDismissTask?.cancel()
        filterDismissTask = nil
        loading = false
        loadingMore = false
        recommendedUsersLoading = false
        filterClosing = false
        showFilter = false
        expandedFilterGroup = nil
    }

    private func loadRecommendedUsers(reset: Bool) async {
        guard auth.isLoggedIn else { return }
        if reset {
            recommendedUsersGeneration &+= 1
            recommendedUsersTask?.cancel()
            recommendedUsersNext = nil
            recommendedUsersEnd = false
            recommendedUsersLoaded = false
            recommendedUsersLoading = true
        } else {
            recommendedUsersLoading = true
        }
        let generation = recommendedUsersGeneration
        let cursor = reset ? nil : recommendedUsersNext
        let repo = repository
        let task = Task { @MainActor in
            do {
                let batch = try await repo.recommendedUsers(nextUrl: cursor)
                guard !Task.isCancelled, generation == recommendedUsersGeneration, auth.isLoggedIn else { return }
                if reset {
                    recommendedUsers = batch.items
                } else {
                    var seen = Set(recommendedUsers.map(\.userId))
                    recommendedUsers.append(contentsOf: batch.items.filter { seen.insert($0.userId).inserted })
                }
                recommendedUsersLoaded = true
                recommendedUsersNext = batch.nextUrl
                if batch.nextUrl == nil { recommendedUsersEnd = true }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, generation == recommendedUsersGeneration, auth.isLoggedIn else { return }
                recommendedUsersLoaded = true
                recommendedUsersEnd = true
            }
            guard generation == recommendedUsersGeneration else { return }
            recommendedUsersLoading = false
        }
        recommendedUsersTask = task
        await task.value
    }

    /// 首屏封面偶发被限流拉空：低并发逐张补图，谁先回来谁先显示。
    private func scheduleTagCoverFill() {
        tagFillTask?.cancel()
        guard tags.contains(where: { $0.thumbUrl.isEmpty }) else { return }
        tagFillTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            await fillTagCoversProgressively(novel: false)
        }
    }

    /// 低并发（2 路）补封面，每张返回后立即写回标签墙。
    private func fillTagCoversProgressively(novel: Bool) async {
        let snapshot = novel ? novelTags : tags
        let missing = snapshot.filter { $0.thumbUrl.isEmpty }.map(\.tag)
        guard !missing.isEmpty else { return }
        let repo = repository
        var next = 0
        await withTaskGroup(of: (String, String).self) { group in
            func addNext() {
                guard next < missing.count else { return }
                let tag = missing[next]
                next += 1
                group.addTask {
                    let cover = await repo.tagCover(tag: tag, novel: novel)
                    return (tag, cover)
                }
            }
            for _ in 0..<min(2, missing.count) { addNext() }
            while let (tag, cover) = await group.next() {
                if Task.isCancelled {
                    group.cancelAll()
                    return
                }
                if !cover.isEmpty {
                    if novel {
                        if let index = novelTags.firstIndex(where: { $0.tag == tag }) {
                            novelTags[index].thumbUrl = cover
                        }
                    } else if let index = tags.firstIndex(where: { $0.tag == tag }) {
                        tags[index].thumbUrl = cover
                    }
                }
                addNext()
            }
        }
    }

    /// 把标签拼进当前搜索词：写成 #标签，多个标签空格分隔即同时满足。
    /// 点标签词条卡里的相关标签：把搜索词换成 `#标签` 并直接搜索。
    private func pickRelatedTag(_ tag: String) {
        let token = SearchQuery.tagToken(tag)
        guard !token.isEmpty else { return }
        session.query = token
        doSearch(token)
    }

    private func searchWithTag(_ tag: String) {
        let token = SearchQuery.tagToken(tag)
        guard !token.isEmpty else { return }
        let parts = session.query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let next: String
        if parts.contains(where: { $0.caseInsensitiveCompare(token) == .orderedSame }) {
            next = parts.joined(separator: " ")
        } else {
            next = (parts + [token]).joined(separator: " ")
        }
        session.query = next
        doSearch(next)
    }

    // MARK: - 标签联想

    private func clearSuggestions() {
        suggestionTask?.cancel()
        suggestionItems = []
        suggestionWord = ""
        suggestionRemoteFailed = false
    }

    private func scheduleSuggestions() {
        suggestionTask?.cancel()
        let query = session.query
        let word = TagCompletion.lastWord(query)
        guard searchFocused, !showFilter, session.searchType != 1, !word.isEmpty else {
            suggestionItems = []
            suggestionWord = ""
            suggestionRemoteFailed = false
            return
        }
        suggestionWord = word
        let loggedIn = auth.isLoggedIn
        let localNames = tagFavorites.items + tags.map(\.tag) + fallbackTagNames
        suggestionTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled, session.query == query, searchFocused, !showFilter else { return }
            var remote: [SuggestedTag]?
            if loggedIn {
                remote = await repository.tagSuggestions(word: word)
            }
            guard !Task.isCancelled, session.query == query, searchFocused, !showFilter else { return }
            let base = remote ?? TagCompletion.local(word, names: localNames)
            suggestionItems = Array(base.filter { !mutes.hiddenTag($0.name) }.prefix(10))
            suggestionRemoteFailed = loggedIn && remote == nil
        }
    }

    private func pickSuggestion(_ name: String, submit: Bool) {
        let next = TagCompletion.replaceLastTag(session.query, name: name)
        if submit {
            searchFocused = false
            clearSuggestions()
            session.query = next
            doSearch(next)
        } else {
            session.query = next + " "
        }
    }

    /// 标签联想浮层：跟在搜索框下方，点候选直接搜索，「填入」只补全。
    @ViewBuilder
    private var tagSuggestionOverlay: some View {
        if searchFocused, !showFilter, session.searchType != 1, !suggestionWord.isEmpty,
           !suggestionItems.isEmpty || suggestionRemoteFailed || !auth.isLoggedIn {
            GeometryReader { geo in
                let anchor = searchFieldFrame == .zero
                    ? CGRect(x: 16, y: 60, width: geo.size.width - 32, height: 44)
                    : searchFieldFrame
                let width = max(1, geo.size.width - 32)
                let x = max(12, min(anchor.minX, geo.size.width - width - 12))
                let y = anchor.maxY + 6
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.001)
                        .frame(width: geo.size.width, height: max(0, geo.size.height - y))
                        .contentShape(Rectangle())
                        .offset(y: y)
                        .onTapGesture {
                            searchFocused = false
                            clearSuggestions()
                        }
                    VStack(alignment: .leading, spacing: 0) {
                        if !auth.isLoggedIn || suggestionRemoteFailed {
                            Text(auth.isLoggedIn ? L10n.searchOnlineSuggestionsAreUnavailableUsing : L10n.searchSignInToUseOnline)
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                            Rectangle()
                                .fill(colors.onSurface.opacity(0.08))
                                .frame(height: 0.5)
                                .padding(.horizontal, 12)
                        }
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 0) {
                                ForEach(Array(suggestionItems.enumerated()), id: \.offset) { _, item in
                                    HStack(spacing: 8) {
                                        Button {
                                            pickSuggestion(item.name, submit: true)
                                        } label: {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.name)
                                                    .font(.system(size: 15, weight: .medium))
                                                    .foregroundStyle(colors.onSurface)
                                                    .lineLimit(1)
                                                if !item.translation.isEmpty {
                                                    Text(item.translation)
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(colors.onSurfaceVariant)
                                                        .lineLimit(1)
                                                }
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        FlatTextButton(text: L10n.searchInsert) {
                                            pickSuggestion(item.name, submit: false)
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                }
                            }
                        }
                        .frame(maxHeight: 300)
                    }
                    .padding(.vertical, 6)
                    .frame(width: width)
                    .liquidGlass(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: Color.black.opacity(0.16), radius: 16, x: 0, y: 8)
                    .offset(x: x, y: y)
                }
            }
            .ignoresSafeArea()
        }
    }

    private func doSearch(_ word: String) {
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        if w.isEmpty { return }
        searchGeneration &+= 1
        let generation = searchGeneration
        searchTask?.cancel()
        searchTask = nil
        loadMoreTask?.cancel()
        loadMoreTask = nil
        loading = false
        loadingMore = false
        selection.cancel()
        searchFocused = false
        clearSuggestions()
        if showFilter || expandedFilterGroup != nil {
            closeFilterMenu()
        }
        session.query = word
        session.error = nil
        let parsed = SearchQuery.parse(w)
        if parsed.isEmpty {
            session.lastQuery = w
            session.searched = true
            session.results = []
            session.novels = []
            session.error = L10n.searchEnterAKeywordOrSearch
            return
        }
        let wantUser = session.searchType == 1 && auth.isLoggedIn
        let wantNovel = session.searchType == 2
        tagInfo = nil
        tagInfoTask?.cancel()
        // 点标签开始搜索时停掉标签墙的后台封面补全，避免和搜索请求并发触发 429。
        tagFillTask?.cancel()
        novelTagFillTask?.cancel()
        // 纯数字且够长（且不是 #标签）：当作作品 PID，直接开详情页（画师 / 小说模式不拦）
        if !wantUser && !wantNovel && parsed.isKeywordOnly,
           parsed.keywords.count == 1,
           let only = parsed.keywords.first,
           only.count >= 6,
           only.allSatisfy({ $0.isNumber }) {
            loading = true
            searchTask = Task { @MainActor in
                let illust = await repository.illustDetail(id: Int64(only) ?? 0)
                guard !Task.isCancelled, generation == searchGeneration else { return }
                loading = false
                if let illust {
                    router.pushDetail(illust)
                } else {
                    session.error = L10n.searchNoArtworkFoundForPid(String(describing: only))
                }
            }
            return
        }
        history.add(w)
        FeatureLogRecorder.shared.record("搜索", detail: "type=\(session.searchType)")
        session.lastQuery = w
        if !wantUser && !wantNovel && parsed.isTagOnly && parsed.tags.count == 1 {
            let tag = parsed.tags[0]
            tagInfoTask = Task {
                let info = await repository.tagInfo(tag: tag)
                guard !Task.isCancelled, session.lastQuery == w else { return }
                tagInfo = info
            }
        }
        loading = true
        session.searched = true
        session.page = 1
        session.endReached = false
        session.nextUrl = nil
        session.users = []
        session.results = []
        session.novels = []
        session.rangeStart = nil
        session.rangeEnd = nil
        searchTask = Task { @MainActor in
            // 现读设置：刚点完排序 / 筛选时组合还没重组，读旧值会导致要点两下
            let sort = SettingsStore.shared.searchSort
            let minBookmarks = auth.isLoggedIn ? SettingsStore.shared.minBookmarks : 0
            let minViews = auth.isLoggedIn ? SettingsStore.shared.minViews : 0
            let range = SearchPeriod.range(SettingsStore.shared.searchPeriod)
            if wantNovel {
                guard !Task.isCancelled, generation == searchGeneration else { return }
                session.rangeStart = range?.start
                session.rangeEnd = range?.end
                do {
                    let batch = try await repository.searchNovelPage(
                        query: w,
                        page: 1,
                        sort: sort,
                        startDate: range?.start,
                        endDate: range?.end
                    )
                    guard !Task.isCancelled, generation == searchGeneration else { return }
                    session.novels = batch.items
                    session.page = batch.nextPage
                    session.endReached = batch.endReached
                    session.nextUrl = batch.nextUrl
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled, generation == searchGeneration else { return }
                    session.error = ErrorText.of(error)
                }
                guard !Task.isCancelled, generation == searchGeneration else { return }
                loading = false
                return
            }
            if wantUser {
                guard !Task.isCancelled, generation == searchGeneration else { return }
                do {
                    let found = try await repository.searchUsers(query: w)
                    guard !Task.isCancelled, generation == searchGeneration else { return }
                    session.users = found
                    if !found.isEmpty {
                        let filled = await repository.fillUserAvatars(found)
                        guard !Task.isCancelled, generation == searchGeneration else { return }
                        session.users = filled
                    }
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled, generation == searchGeneration else { return }
                    session.error = ErrorText.of(error)
                }
            } else {
                guard !Task.isCancelled, generation == searchGeneration else { return }
                session.rangeStart = range?.start
                session.rangeEnd = range?.end
                do {
                    let batch = try await repository.searchFiltered(
                        query: w,
                        startPage: 1,
                        sort: sort,
                        minBookmarks: minBookmarks,
                        minViews: minViews,
                        startDate: range?.start,
                        endDate: range?.end
                    )
                    guard !Task.isCancelled, generation == searchGeneration else { return }
                    session.results = batch.items
                    session.page = batch.nextPage
                    session.endReached = batch.endReached
                    session.nextUrl = batch.nextUrl
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled, generation == searchGeneration else { return }
                    session.error = ErrorText.of(error)
                }
            }
            guard !Task.isCancelled, generation == searchGeneration else { return }
            loading = false
        }
    }

    private func loadMore() {
        if loading || loadingMore || !session.searched || session.endReached || session.error != nil {
            return
        }
        if session.searchType == 1 { return }
        loadingMore = true
        let generation = searchGeneration
        let searchType = session.searchType
        let query = session.lastQuery
        let page = session.page
        let nextUrl = session.nextUrl
        let rangeStart = session.rangeStart
        let rangeEnd = session.rangeEnd
        loadMoreTask?.cancel()
        loadMoreTask = Task { @MainActor in
            let sort = SettingsStore.shared.searchSort
            let minBookmarks = auth.isLoggedIn ? SettingsStore.shared.minBookmarks : 0
            let minViews = auth.isLoggedIn ? SettingsStore.shared.minViews : 0
            var keepLoadingWhenFilteredOut = false
            if searchType == 2 {
                do {
                    let batch = try await repository.searchNovelPage(
                        query: query,
                        page: page,
                        sort: sort,
                        startDate: rangeStart,
                        endDate: rangeEnd,
                        startNextUrl: nextUrl
                    )
                    guard !Task.isCancelled, generation == searchGeneration else { return }
                    var seen = Set(session.novels.map(\.id))
                    session.novels.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
                    session.page = batch.nextPage
                    session.nextUrl = batch.nextUrl
                    if batch.endReached { session.endReached = true }
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled, generation == searchGeneration else { return }
                }
            } else {
                do {
                    let batch = try await repository.searchFiltered(
                        query: query,
                        startPage: page,
                        sort: sort,
                        minBookmarks: minBookmarks,
                        minViews: minViews,
                        startDate: rangeStart,
                        endDate: rangeEnd,
                        startNextUrl: nextUrl
                    )
                    guard !Task.isCancelled, generation == searchGeneration else { return }
                    var seen = Set(session.results.map(\.id))
                    session.results.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
                    session.page = batch.nextPage
                    session.nextUrl = batch.nextUrl
                    if batch.endReached {
                        session.endReached = true
                    }
                    keepLoadingWhenFilteredOut = !session.endReached
                        && !session.results.isEmpty
                        && ContentFilter.visible(session.results).isEmpty
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled, generation == searchGeneration else { return }
                }
            }
            guard !Task.isCancelled, generation == searchGeneration else { return }
            loadingMore = false
            if keepLoadingWhenFilteredOut {
                loadMore()
            }
        }
    }
}

private struct FilterButtonFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}

@MainActor
private struct TagInfoCard: View {
    let info: TagInfo
    let isFavorite: Bool
    let onToggleFavorite: () -> Void
    var onPickTag: (String) -> Void = { _ in }

    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var ai = AiSettings.shared
    @State private var expanded = false
    @State private var translated: String?

    private var related: [String] {
        var seen = Set<String>()
        return (info.children + info.siblings).filter { tag in
            tag != info.tag && seen.insert(tag).inserted
        }
    }

    private var shownTranslation: String {
        let trimmed = info.translation.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == info.tag ? "" : trimmed
    }

    private var abstractText: String {
        translated ?? info.abstract
    }

    private var hasMore: Bool {
        !info.description.isEmpty || !related.isEmpty || abstractText.count > 72
    }

    private var autoNote: String {
        translated != nil ? L10n.searchAutoTranslatedTo(ai.targetLang) : ""
    }

    private var shareText: String {
        let encoded = info.tag
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)?
            .replacingOccurrences(of: "/", with: "%2F") ?? info.tag
        var text = "#\(info.tag)"
        if !shownTranslation.isEmpty { text += L10n.searchLabel(shownTranslation) }
        text += "\nhttps://www.pixiv.net/tags/\(encoded)/artworks"
        return text
    }

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            ZStack(alignment: .top) {
                if !info.coverUrl.isEmpty {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 236)
                        .overlay {
                            RemoteImage(url: info.coverUrl, contentMode: .fill) {
                                colors.surfaceVariant
                            }
                        }
                        .clipped()
                        .opacity(colorScheme == .dark ? 0.22 : 0.30)
                    LinearGradient(
                        stops: [
                            .init(color: colors.card.opacity(0.10), location: 0),
                            .init(color: colors.card.opacity(0.62), location: 0.55),
                            .init(color: colors.card, location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 236)
                }
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("#\(info.tag)")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(1)
                        if !shownTranslation.isEmpty {
                            Text(shownTranslation)
                                .font(.system(size: 14))
                                .foregroundStyle(colors.primary)
                                .lineLimit(1)
                        }
                        if info.workCount > 0 {
                            Text("\(L10n.searchWorks) \(formatCount(info.workCount))")
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(1)
                        }
                    }
                    HStack(spacing: 10) {
                        Button {
                            Haptics.shared.impact(.light)
                            onToggleFavorite()
                        } label: {
                            pillLabel(text: isFavorite ? L10n.searchFollowing : L10n.searchFollowTag)
                        }
                        .buttonStyle(.plain)
                        ShareLink(item: shareText) {
                            pillLabel(text: L10n.searchShareTag)
                        }
                        .buttonStyle(.plain)
                    }
                    Rectangle()
                        .fill(colors.dividerLine)
                        .frame(height: 0.6)
                    if !abstractText.isEmpty {
                        Text(abstractText)
                            .font(.system(size: 13))
                            .foregroundStyle(colors.onSurface)
                            .lineSpacing(3)
                            .lineLimit(expanded ? nil : 3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if hasMore || !autoNote.isEmpty {
                        HStack(spacing: 8) {
                            if hasMore {
                                Button {
                                    Haptics.shared.impact(.light)
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        expanded.toggle()
                                    }
                                } label: {
                                    Text(expanded ? L10n.novelCollapse : L10n.novelShow)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(colors.primary)
                                        .padding(.vertical, 3)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            if !autoNote.isEmpty {
                                Text(autoNote)
                                    .font(.system(size: 11))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    if expanded, !info.description.isEmpty {
                        Rectangle()
                            .fill(colors.dividerLine)
                            .frame(height: 0.6)
                        Text(info.description)
                            .font(.system(size: 13))
                            .foregroundStyle(colors.onSurface)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if expanded, !related.isEmpty {
                        Rectangle()
                            .fill(colors.dividerLine)
                            .frame(height: 0.6)
                        Text(L10n.searchRelatedTags)
                            .font(.system(size: 11))
                            .foregroundStyle(colors.onSurfaceVariant)
                        ChipFlowLayout(spacing: 8) {
                            ForEach(related, id: \.self) { tag in
                                TagChip(tag: tag) {
                                    onPickTag(tag)
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .onChange(of: info.tag) { _, _ in
            expanded = false
        }
        .task(id: "\(info.tag)|\(info.abstract)|\(ai.targetLang)") {
            let cached = TagAbstractTranslation.cached(text: info.abstract, language: ai.targetLang)
            translated = cached
            guard cached == nil, !info.abstract.isEmpty else { return }
            let result = await TagAbstractTranslation.translate(text: info.abstract, language: ai.targetLang)
            guard !Task.isCancelled else { return }
            if let result, !result.isEmpty {
                translated = result
            }
        }
    }

    private func pillLabel(text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(colors.onSurface.opacity(0.86))
            .lineLimit(1)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(
                Capsule(style: .continuous)
                    .fill(colorScheme == .dark ? colors.surfaceContainer : Color.white)
            )
            .shadow(color: Color.black.opacity(colorScheme == .light ? 0.08 : 0), radius: 2, x: 0, y: 1)
            .contentShape(Capsule(style: .continuous))
    }
}

private struct SearchFieldFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}
