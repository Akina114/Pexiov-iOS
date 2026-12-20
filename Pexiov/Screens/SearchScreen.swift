import SwiftUI
import PexiovCore

/// 搜索页（对应原版 `SearchScreen.kt`）：
/// 作品 / 画师 / 小说；热度 / 最新排序；筛选面板（最低收藏数 + 最低浏览量）；标签墙 + 搜索历史；PID 直开详情。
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

    @State private var loading = false
    @State private var loadingMore = false
    @State private var showFilter = false
    @State private var tags: [RecommendedTag] = []
    @State private var didConsumePending = false
    @State private var pendingBookmarks = 0
    @State private var pendingViews = 0
    @State private var searchTask: Task<Void, Never>?
    @FocusState private var searchFocused: Bool

    private let repository = PixivRepository.shared

    private let fallbackTagNames = [
        "初音ミク", "オリジナル", "ブルーアーカイブ", "原神",
        "Fate/GrandOrder", "女の子", "背景", "立ち絵", "ウマ娘",
    ]

    private var activeFilters: Int {
        (settings.minBookmarks > 0 ? 1 : 0) + (settings.minViews > 0 ? 1 : 0)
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
        .sheet(isPresented: $showFilter) {
            FilterSheetView(
                pendingBookmarks: $pendingBookmarks,
                pendingViews: $pendingViews,
                onReset: {
                    pendingBookmarks = 0
                    pendingViews = 0
                },
                onApply: {
                    settings.updateMinBookmarks(pendingBookmarks)
                    settings.updateMinViews(pendingViews)
                    showFilter = false
                    if session.searched && !session.lastQuery.isEmpty {
                        doSearch(session.lastQuery)
                    }
                }
            )
            .presentationDetents([.height(470)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
            .presentationBackground(.ultraThinMaterial)
        }
        .onChange(of: showFilter) { _, open in
            if open {
                pendingBookmarks = settings.minBookmarks
                pendingViews = settings.minViews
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
        return session.results.isEmpty ? "results-empty" : "results"
    }

    // MARK: - 顶栏（搜索框 + 类型 + 排序 / 筛选）

    @ViewBuilder
    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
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
                    TextField("标签 / PID / 画师名", text: $session.query)
                        .font(.system(size: 16))
                        .foregroundStyle(colors.onSurface)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .focused($searchFocused)
                        .onSubmit {
                            doSearch(session.query)
                        }
                    if !session.query.isEmpty {
                        Button {
                            session.query = ""
                            searchFocused = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(colors.onSurfaceVariant.opacity(0.7))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .glassCapsule()

                Button {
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

            NexioSegmentedControl(
                options: ["作品", "画师", "小说"],
                selectedIndex: session.searchType,
                selectOnPress: true,
                surfaceAlpha: material.segmentedGlassAlpha,
                onSelect: { index in
                    if index != session.searchType {
                        session.searchType = index
                        if session.searched && !session.lastQuery.isEmpty {
                            doSearch(session.lastQuery)
                        }
                    }
                }
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 4)

            if auth.isLoggedIn && session.searchType == 0 {
                HStack(spacing: 8) {
                    NexioSegmentedControl(
                        options: ["热度", "最新"],
                        selectedIndex: settings.searchSort,
                        selectOnPress: true,
                        surfaceAlpha: material.segmentedGlassAlpha,
                        onSelect: { index in
                            settings.updateSearchSort(index)
                            if session.searched && !session.lastQuery.isEmpty {
                                doSearch(session.lastQuery)
                            }
                        }
                    )
                    FlatTextButton(text: activeFilters > 0 ? "筛选 \(activeFilters)" : "筛选") {
                        showFilter = true
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            } else if !auth.isLoggedIn {
                Text("未登录 · 网页接口只按最新排序，登录后可筛选")
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
            }
        }
        .padding(.bottom, 2)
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
                    if settings.searchSort != 0 {
                        settings.updateSearchSort(0)
                    }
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
        } else if session.results.isEmpty {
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
        } else {
            resultsList
        }
    }

    private var emptyResultText: String {
        if settings.minBookmarks > 0 || settings.minViews > 0 {
            return settings.searchSort == 1
                ? "按最新里很少有这么高门槛的作品，换热度或放宽筛选试试"
                : "没有满足筛选条件的作品，试试放宽门槛"
        }
        return "没有找到相关作品"
    }

    private var endText: String {
        if !auth.isLoggedIn { return "到底啦" }
        if settings.searchSort == 1 { return "已按最新排序加载到底" }
        if auth.isPremium { return "已加载全部热度结果" }
        return "热度前 30 条已加载完 · 会员可看全部"
    }

    @ViewBuilder
    private var resultsList: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 10) {
                ForEach(Array(session.results.enumerated()), id: \.offset) { index, illust in
                    IllustCard(illust: illust, showRank: false, showBookmarks: true) {
                        router.pushDetail(illust, sourceContext: ZoomContext.search)
                    }
                    .onAppear {
                        if index >= session.results.count - 3 {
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
        session.query = word
        session.error = nil
        let wantUser = session.searchType == 1 && auth.isLoggedIn
        let wantNovel = session.searchType == 2
        // 纯数字且够长：当作作品 PID，直接开详情页（画师 / 小说模式不拦）
        if !wantUser && !wantNovel && w.count >= 6 && w.allSatisfy({ $0.isNumber }) {
            loading = true
            searchTask?.cancel()
            searchTask = Task {
                let illust = await repository.illustDetail(id: Int64(w) ?? 0)
                loading = false
                if let illust {
                    router.pushDetail(illust)
                } else {
                    session.error = "没找到 PID \(w) 的作品"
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
        searchTask?.cancel()
        searchTask = Task {
            // 小说走独立接口，没有排序 / 收藏数筛选
            if wantNovel {
                do {
                    session.novels = try await repository.searchNovels(query: w)
                } catch {
                    session.error = ErrorText.of(error)
                }
                loading = false
                return
            }
            let popular = SettingsStore.shared.searchSort == 0
            let minBookmarks = auth.isLoggedIn ? SettingsStore.shared.minBookmarks : 0
            let minViews = auth.isLoggedIn ? SettingsStore.shared.minViews : 0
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
                do {
                    let batch = try await repository.searchFiltered(
                        query: w,
                        startPage: 1,
                        popular: popular,
                        minBookmarks: minBookmarks,
                        minViews: minViews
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
            do {
                let batch = try await repository.searchFiltered(
                    query: session.lastQuery,
                    startPage: session.page,
                    popular: settings.searchSort == 0,
                    minBookmarks: auth.isLoggedIn ? settings.minBookmarks : 0,
                    minViews: auth.isLoggedIn ? settings.minViews : 0
                )
                var seen = Set(session.results.map(\.id))
                session.results.append(contentsOf: batch.items.filter { seen.insert($0.id).inserted })
                session.page = batch.nextPage
                if batch.endReached {
                    session.endReached = true
                }
            } catch {
                // 加载更多失败保持原样，不打断已有结果
            }
            loadingMore = false
        }
    }
}
