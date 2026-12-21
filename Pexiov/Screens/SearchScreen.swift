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

    @State private var loading = false
    @State private var loadingMore = false
    @State private var showFilter = false
    @State private var filterClosing = false
    @State private var expandedFilterGroup: FilterMenuGroup?
    @State private var filterButtonFrame: CGRect = .zero
    @State private var filterDismissTask: Task<Void, Never>?
    @State private var tags: [RecommendedTag] = []
    @State private var didConsumePending = false
    @State private var searchTask: Task<Void, Never>?
    @FocusState private var searchFocused: Bool

    private let repository = PixivRepository.shared

    private let fallbackTagNames = [
        "初音ミク", "オリジナル", "ブルーアーカイブ", "原神",
        "Fate/GrandOrder", "女の子", "背景", "立ち絵", "ウマ娘",
    ]

    private var activeFilters: Int {
        let thresholdCount = auth.isLoggedIn
            ? (settings.minBookmarks > 0 ? 1 : 0) + (settings.minViews > 0 ? 1 : 0)
            : 0
        return thresholdCount + (settings.searchPeriod != SearchPeriod.all ? 1 : 0)
    }

    /// 列表实际展示的结果：统一过 R-18 / R-18G / AI / 本地屏蔽过滤。
    private var shownResults: [Illust] {
        ContentFilter.visible(session.results)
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
            filterOverlay
        }
        .onPreferenceChange(FilterButtonFrameKey.self) { frame in
            filterButtonFrame = frame
        }
        .environment(\.pexiovZoomContext, ZoomContext.search)
        .task(id: auth.isLoggedIn) {
            await loadTags()
        }
        .task {
            if !didConsumePending {
                didConsumePending = true
                if let pending = session.pendingQuery {
                    session.pendingQuery = nil
                    session.query = pending
                    doSearch(pending)
                }
            }
        }
    }

    /// 内容阶段（loading / error / 标签墙 / 画师 / 小说 / 空结果 / 结果列表）：切换时 0.2s 交叉淡入。
    private var contentPhase: String {
        if loading { return "loading" }
        if session.error != nil { return "error" }
        if !session.searched { return "tags" }
        if session.searchType == 1 && auth.isLoggedIn { return session.users.isEmpty ? "users-empty" : "users" }
        if session.searchType == 2 { return session.novels.isEmpty ? "novels-empty" : "novels" }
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
                    TextField("关键词 / #标签 / PID / 画师名", text: $session.query)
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

                Button {
                    closeFilterMenu()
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
                .accessibilityLabel("清空")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            HStack(spacing: 8) {
                NexioSegmentedControl(
                    options: ["作品", "画师", "小说"],
                    selectedIndex: session.searchType,
                    selectOnPress: true,
                    surfaceAlpha: material.segmentedGlassAlpha,
                    onSelect: { index in
                        if index != session.searchType {
                            closeFilterMenu()
                            session.searchType = index
                            if session.searched && !session.lastQuery.isEmpty {
                                doSearch(session.lastQuery)
                            }
                        }
                    }
                )
                if session.searchType == 0 {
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
        .accessibilityLabel(activeFilters > 0 ? "筛选，已启用 \(activeFilters) 项" : "筛选")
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
                    isLoggedIn: auth.isLoggedIn,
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
                FlatTextButton(text: "再试一次") {
                    let retry = session.lastQuery.isEmpty ? session.query : session.lastQuery
                    if !retry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        doSearch(retry)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !session.searched {
            TagWall(
                tags: tags,
                availableWidth: metrics.contentWidth - 24,
                onPickTag: { tag in
                    session.query = tag
                    doSearch(tag)
                }
            )
        } else if session.searchType == 1 && auth.isLoggedIn {
            if session.users.isEmpty {
                ScrollView(showsIndicators: false) {
                    StateCard(text: "没有找到相关画师")
                        .padding(16)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(session.users) { user in
                            NexioCard(cornerRadius: 20, padding: 0) {
                                AuthorRow(
                                    userName: user.name,
                                    userId: user.userId,
                                    onOpenUser: { router.push(.user($0)) }
                                )
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
        } else if session.searchType == 2 {
            if session.novels.isEmpty {
                ScrollView(showsIndicators: false) {
                    StateCard(text: "没有找到相关小说")
                        .padding(16)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(session.novels) { novel in
                            NovelCard(novel: novel) {
                                router.push(.novel(novel))
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
        } else if shownResults.isEmpty {
            VStack(spacing: 10) {
                StateCard(text: emptyResultText)
                if !session.endReached {
                    FlatTextButton(text: loadingMore ? "继续查找中…" : "继续往后找") {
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
            return "本页作品已被当前设置过滤"
        }
        if auth.isLoggedIn && (settings.minBookmarks > 0 || settings.minViews > 0) {
            return settings.searchSort != 0
                ? "按最新/最早里很少有这么高门槛的作品，换热门或放宽筛选试试"
                : "没有满足筛选条件的作品，试试放宽门槛"
        }
        if settings.searchPeriod != SearchPeriod.all {
            return "所选时间范围内没有找到相关作品，试试放宽时间范围"
        }
        return "没有找到相关作品"
    }

    private var endText: String {
        switch settings.searchSort {
        case 1: return "已按最新排序加载到底"
        case 2: return "已按最早排序加载到底"
        default: break
        }
        if !auth.isLoggedIn { return "到底啦" }
        if auth.isPremium { return "已加载全部热度结果" }
        return "热度前 30 条已加载完 · 会员可看全部"
    }

    @ViewBuilder
    private var resultsList: some View {
        let items = shownResults
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, illust in
                    IllustCard(illust: illust, showRank: false, showBookmarks: true) {
                        router.pushDetail(illust, sourceContext: ZoomContext.search)
                    }
                    .onAppear {
                        if index >= items.count - 3 {
                            loadMore()
                        }
                    }
                }
                if loadingMore {
                    ProgressView()
                        .padding(16)
                } else if !session.endReached {
                    FlatTextButton(text: "加载更多") {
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

    private func loadTags() async {
        if auth.isLoggedIn {
            let loaded = await repository.recommendedTags(limit: 9)
            tags = loaded
        } else {
            let fallback = await repository.fallbackTags(limit: 9)
            if fallback.isEmpty {
                tags = fallbackTagNames.prefix(9).map { RecommendedTag(tag: $0, thumbUrl: "", bookmarkCount: 0) }
            } else {
                tags = fallback
            }
        }
    }

    private func doSearch(_ word: String) {
        if loading { return }
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        if w.isEmpty { return }
        searchFocused = false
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
            session.error = "请输入关键词，或用 #标签 搜索"
            return
        }
        let wantUser = session.searchType == 1 && auth.isLoggedIn
        let wantNovel = session.searchType == 2
        // 纯数字且够长（且不是 #标签）：当作作品 PID，直接开详情页（画师 / 小说模式不拦）
        if !wantUser && !wantNovel && parsed.isKeywordOnly,
           parsed.keywords.count == 1,
           let only = parsed.keywords.first,
           only.count >= 6,
           only.allSatisfy({ $0.isNumber }) {
            loading = true
            searchTask?.cancel()
            searchTask = Task {
                let illust = await repository.illustDetail(id: Int64(only) ?? 0)
                loading = false
                if let illust {
                    router.pushDetail(illust)
                } else {
                    session.error = "没找到 PID \(only) 的作品"
                }
            }
            return
        }
        history.add(w)
        session.lastQuery = w
        loading = true
        session.searched = true
        session.page = 1
        session.endReached = false
        session.users = []
        session.results = []
        session.novels = []
        session.rangeStart = nil
        session.rangeEnd = nil
        searchTask?.cancel()
        searchTask = Task {
            // 小说走独立接口，没有排序 / 收藏数 / 时间范围筛选
            if wantNovel {
                do {
                    session.novels = try await repository.searchNovels(query: w)
                } catch {
                    session.error = ErrorText.of(error)
                }
                loading = false
                return
            }
            // 现读设置：刚点完排序 / 筛选时组合还没重组，读旧值会导致要点两下
            let sort = SettingsStore.shared.searchSort
            let minBookmarks = auth.isLoggedIn ? SettingsStore.shared.minBookmarks : 0
            let minViews = auth.isLoggedIn ? SettingsStore.shared.minViews : 0
            let range = SearchPeriod.range(SettingsStore.shared.searchPeriod)
            if wantUser {
                do {
                    let found = try await repository.searchUsers(query: w)
                    session.users = found
                    if !found.isEmpty {
                        session.users = await repository.fillUserAvatars(found)
                    }
                } catch {
                    session.error = ErrorText.of(error)
                }
            } else {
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
                    session.results = batch.items
                    session.page = batch.nextPage
                    session.endReached = batch.endReached
                } catch {
                    session.error = ErrorText.of(error)
                }
            }
            loading = false
        }
    }

    private func loadMore() {
        if loading || loadingMore || !session.searched || session.endReached || session.error != nil {
            return
        }
        if session.searchType == 2 { return }
        loadingMore = true
        Task {
            var keepLoadingWhenFilteredOut = false
            do {
                let batch = try await repository.searchFiltered(
                    query: session.lastQuery,
                    startPage: session.page,
                    sort: settings.searchSort,
                    minBookmarks: auth.isLoggedIn ? settings.minBookmarks : 0,
                    minViews: auth.isLoggedIn ? settings.minViews : 0,
                    startDate: session.rangeStart,
                    endDate: session.rangeEnd
                )
                var seen = Set(session.results.map(\.id))
                session.results.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
                session.page = batch.nextPage
                if batch.endReached {
                    session.endReached = true
                }
                keepLoadingWhenFilteredOut = !session.endReached
                    && !session.results.isEmpty
                    && ContentFilter.visible(session.results).isEmpty
            } catch {
                // 加载更多失败保持原样，不打断已有结果
            }
            loadingMore = false
            // 追加的一批全部被内容过滤/屏蔽时继续往后翻，不让人对着空白等。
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
