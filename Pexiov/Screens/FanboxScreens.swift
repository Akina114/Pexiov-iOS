import SwiftUI
import UIKit
import PexiovCore

// MARK: - FANBOX 首页（关注 / 推荐）

@MainActor
struct FanboxHomeScreen: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.pexiovColors) private var colors

    @State private var scrollOffset: CGFloat = 0
    @State private var tab = 0
    @State private var limit = 12
    @State private var creators: [FanboxCreator] = []
    @State private var official: [FanboxPost] = []
    @State private var loading = true
    @State private var loadingMore = false
    @State private var error: String?
    @State private var endReached = false
    @State private var attempt = 0
    @State private var officialAttempt = 0
    @State private var recommendedMoreError: String?

    @State private var followCreators: [FanboxCreator] = []
    @State private var followPosts: [FanboxPost] = []
    @State private var followLoading = false
    @State private var followError: String?
    @State private var followAttempt = 0
    @State private var followOwner: Int64 = 0

    private var loggedIn: Bool {
        auth.isLoggedIn && auth.userId > 0
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    NexioSegmentedControl(
                        options: [I18n.t("关注"), I18n.t("推荐")],
                        selectedIndex: tab,
                        selectOnPress: true
                    ) { index in
                        tab = index
                    }
                    searchEntry
                    if tab == 0 {
                        followSection
                    } else {
                        recommendedSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                .padding(.bottom, 32)
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: "FANBOX",
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "arrow.clockwise", label: I18n.t("刷新"), size: 40, iconSize: 17) {
                        if tab == 0 {
                            followAttempt += 1
                        } else {
                            attempt += 1
                            officialAttempt += 1
                        }
                    }
                    .disabled(loading || followLoading)
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: attempt) {
            await loadRecommended()
        }
        .task(id: officialAttempt) {
            await loadOfficial(force: officialAttempt > 0)
        }
        .task(id: "\(tab)|\(loggedIn)|\(auth.userId)|\(followAttempt)") {
            let uid = loggedIn ? auth.userId : 0
            if followOwner != uid {
                followOwner = uid
                followCreators = []
                followPosts = []
                followError = nil
            }
            await loadFollowing()
        }
    }

    private var searchEntry: some View {
        NexioCard(cornerRadius: 18, padding: 12) {
            Button {
                Haptics.shared.impact(.light)
                router.push(.fanboxSearch(""))
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant)
                    Text("🔍 \(I18n.t("搜索创作者・标签"))")
                        .font(.system(size: 14))
                        .foregroundStyle(colors.onSurface)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant.opacity(0.6))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var followSection: some View {
        if !loggedIn {
            NexioCard(cornerRadius: 20, padding: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(I18n.t("登录 pixiv 后，这里先显示你关注的、开了 FANBOX 的作者和他们的最新投稿喵"))
                        .font(.system(size: 13))
                        .foregroundStyle(colors.onSurfaceVariant)
                    FlatTextButton(text: I18n.t("登录"), primary: true) {
                        router.push(.login)
                    }
                }
            }
        } else if followLoading && followCreators.isEmpty {
            loadingRow
        } else if let followError, followCreators.isEmpty {
            errorBlock(followError) {
                followAttempt += 1
            }
        } else if followCreators.isEmpty && !followLoading {
            StateCard(text: I18n.t("你关注的作者里还没有开 FANBOX 的喵"))
        } else {
            HStack(spacing: 8) {
                SmallTitle(text: "\(I18n.t("我关注的作者")) · \(followCreators.count)")
                FlatTextButton(text: I18n.t("查看全部")) {
                    router.push(.fanboxFollowing)
                }
            }
            if let followError, !followError.isEmpty {
                HStack(spacing: 8) {
                    Text(followError)
                        .font(.system(size: 11.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(2)
                    FlatTextButton(text: I18n.t("重试")) {
                        followAttempt += 1
                    }
                }
                .padding(.horizontal, 4)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(followCreators) { creator in
                        Button {
                            Haptics.shared.impact(.light)
                            router.push(.fanboxCreator(creator.creatorId))
                        } label: {
                            VStack(spacing: 4) {
                                FanboxImage(url: creator.iconUrl, maxPixel: 160)
                                    .frame(width: 52, height: 52)
                                    .clipShape(Circle())
                                Text(creator.name)
                                    .font(.system(size: 11))
                                    .foregroundStyle(colors.onSurface)
                                    .lineLimit(1)
                                    .frame(width: 68)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            if followPosts.isEmpty {
                if !followLoading {
                    Text(I18n.t("关注的作者最近还没发投稿喵"))
                        .font(.system(size: 13))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .padding(.vertical, 8)
                }
            } else {
                SmallTitle(text: I18n.t("关注作者的最新投稿"))
                ForEach(followPosts) { post in
                    FanboxPostCard(post: post) {
                        router.push(.fanboxPost(post.id, post.title))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var recommendedSection: some View {
        if loading && creators.isEmpty {
            loadingRow
        }
        if let error, creators.isEmpty {
            errorBlock(error) {
                attempt += 1
            }
        }
        if !creators.isEmpty {
            SmallTitle(text: I18n.t("为您推荐的创作者"))
            ForEach(creators) { creator in
                FanboxCreatorTile(creator: creator) {
                    router.push(.fanboxCreator(creator.creatorId))
                }
            }
            if loadingMore {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else if let recommendedMoreError {
                VStack(spacing: 8) {
                    Text(recommendedMoreError)
                        .font(.system(size: 11.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                    FlatTextButton(text: I18n.t("重试")) {
                        loadMoreRecommended()
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            } else if !endReached {
                FlatTextButton(text: I18n.t("查看更多")) {
                    loadMoreRecommended()
                }
                .frame(maxWidth: .infinity)
            }
        }
        if !official.isEmpty {
            SmallTitle(text: I18n.t("来自 FANBOX 的最新消息"))
            ForEach(official) { post in
                FanboxPostCard(post: post) {
                    router.push(.fanboxPost(post.id, post.title))
                }
            }
        }
    }

    private var loadingRow: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text(I18n.t("正在加载…"))
                .font(.system(size: 12))
                .foregroundStyle(colors.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private func errorBlock(_ message: String, retry: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            StateCard(text: message)
            FlatTextButton(text: I18n.t("重试"), primary: true) {
                retry()
            }
        }
    }

    private func loadRecommended() async {
        if creators.isEmpty { loading = true }
        error = nil
        recommendedMoreError = nil
        do {
            let list = try await FanboxService.shared.recommendedCreators(limit: limit)
            guard !Task.isCancelled else { return }
            creators = list
            if list.count < limit || list.count >= 60 {
                endReached = true
            } else {
                endReached = false
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            if creators.isEmpty { self.error = FanboxService.message(for: error) }
        }
        loadingMore = false
        loading = false
    }

    private func loadMoreRecommended() {
        guard !loading, !loadingMore, !endReached else { return }
        let next = min(limit * 2, 60)
        if next == limit {
            endReached = true
            return
        }
        loadingMore = true
        recommendedMoreError = nil
        let requested = next
        Task { @MainActor in
            defer { loadingMore = false }
            do {
                let list = try await FanboxService.shared.recommendedCreators(limit: requested)
                guard !Task.isCancelled else { return }
                creators = list
                limit = requested
                endReached = list.count < requested || list.count >= 60
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                // 失败时不推进 limit，保留当前列表与页数，给尾部重试入口。
                recommendedMoreError = FanboxService.message(for: error)
            }
        }
    }

    private func loadOfficial(force: Bool = false) async {
        guard force || official.isEmpty else { return }
        do {
            let list = try await FanboxService.shared.officialPosts(limit: 5)
            guard !Task.isCancelled else { return }
            official = list
        } catch {
            // 官方消息非关键路径，失败保留已有内容；下一次手动刷新会再次尝试。
        }
    }

    private func loadFollowing() async {
        guard tab == 0, loggedIn else {
            followLoading = false
            return
        }
        followLoading = true
        followError = nil
        do {
            let force = followAttempt > 0
            let people = try await FanboxService.shared.followingCreators(force: force)
            let posts = try await FanboxService.shared.followingFeed(force: force)
            guard !Task.isCancelled else { return }
            followCreators = people
            followPosts = posts
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            followError = FanboxService.message(for: error)
        }
        followLoading = false
    }
}

// MARK: - FANBOX 搜索

@MainActor
struct FanboxSearchScreen: View {
    let initialQuery: String

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors

    @State private var input: String
    @State private var query = ""
    @State private var searched = false
    @State private var loading = false
    @State private var error: String?
    @State private var tags: [FanboxTagCount] = []
    @State private var creators: [FanboxCreator] = []
    @State private var totalCount = 0
    @State private var nextPage: Int?
    @State private var loadingMore = false
    @State private var loadMoreError: String?
    @State private var endReached = false
    @State private var searchGeneration = 0
    @State private var didInitial = false
    @State private var scrollOffset: CGFloat = 0

    init(initialQuery: String) {
        self.initialQuery = initialQuery
        _input = State(initialValue: initialQuery)
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    searchCard
                    if !searched {
                        Text(I18n.t("像官网一样搜索 FANBOX 的创作者和标签喵"))
                            .font(.system(size: 13))
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                    if loading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(I18n.t("正在加载…"))
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    }
                    if let error, !loading {
                        VStack(spacing: 8) {
                            StateCard(text: error)
                            FlatTextButton(text: I18n.t("重试"), primary: true) {
                                doSearch(query)
                            }
                        }
                    }
                    if !loading, error == nil, !tags.isEmpty {
                        SmallTitle(text: I18n.t("标签"))
                        FanboxChipFlow(horizontalInset: 32) {
                            ForEach(tags.prefix(20)) { tag in
                                FanboxChip(text: "#\(tag.value) \(tag.count)") {
                                    router.push(.fanboxTag(tag.value))
                                }
                            }
                        }
                    }
                    if !loading, error == nil, !creators.isEmpty {
                        SmallTitle(text: "\(I18n.t("创作者")) · \(totalCount)")
                        ForEach(creators) { creator in
                            FanboxCreatorRow(creator: creator) {
                                router.push(.fanboxCreator(creator.creatorId))
                            }
                        }
                        FanboxListTail(
                            loadingMore: loadingMore,
                            endReached: endReached,
                            endText: I18n.t("没有更多创作者了"),
                            error: loadMoreError,
                            onMore: loadMore
                        )
                    }
                    if searched, !loading, error == nil, tags.isEmpty, creators.isEmpty {
                        StateCard(text: I18n.t("没有找到相关创作者或标签"))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                .padding(.bottom, 32)
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: I18n.t("搜索 FANBOX"),
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: initialQuery) {
            guard !didInitial else { return }
            didInitial = true
            if !initialQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                input = initialQuery
                doSearch(initialQuery)
            }
        }
    }

    private var searchCard: some View {
        NexioCard(cornerRadius: 18, padding: 12) {
            HStack(spacing: 8) {
                TextField(I18n.t("搜索创作者或标签，例如 猫"), text: $input)
                    .font(.system(size: 15))
                    .foregroundStyle(colors.onSurface)
                    .textFieldStyle(.plain)
                    .submitLabel(.search)
                    .onSubmit {
                        doSearch(input)
                    }
                FlatTextButton(text: I18n.t("搜索"), primary: true) {
                    doSearch(input)
                }
            }
        }
    }

    private func doSearch(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searchGeneration += 1
        let token = searchGeneration
        query = q
        searched = true
        loading = true
        error = nil
        loadMoreError = nil
        loadingMore = false
        tags = []
        creators = []
        totalCount = 0
        nextPage = nil
        endReached = false
        Task { @MainActor in
            defer { if token == searchGeneration { loading = false } }
            var pageResult: FanboxCreatorPage?
            var failure: String?
            var tagResult: [FanboxTagCount] = []
            do {
                async let creatorsRequest = FanboxService.shared.searchCreators(query: q, page: 1)
                async let tagsRequest = FanboxService.shared.searchTags(query: q)
                pageResult = try await creatorsRequest
                tagResult = (try? await tagsRequest) ?? []
            } catch is CancellationError {
                return
            } catch {
                failure = FanboxService.message(for: error)
            }
            guard token == searchGeneration else { return }
            tags = tagResult
            if let failure {
                error = failure
            } else if let page = pageResult {
                creators = page.items
                totalCount = page.count
                nextPage = page.nextPage
                if page.nextPage == nil || page.items.isEmpty {
                    endReached = true
                }
            }
        }
    }

    private func loadMore() {
        guard let page = nextPage, !loading, !loadingMore, !endReached else { return }
        loadingMore = true
        loadMoreError = nil
        let token = searchGeneration
        let q = query
        Task { @MainActor in
            defer { if token == searchGeneration { loadingMore = false } }
            var pageResult: FanboxCreatorPage?
            var failure: String?
            do {
                pageResult = try await FanboxService.shared.searchCreators(query: q, page: page)
            } catch is CancellationError {
                return
            } catch {
                failure = FanboxService.message(for: error)
            }
            guard token == searchGeneration else { return }
            if let failure {
                loadMoreError = failure
            } else if let result = pageResult {
                var seen = Set(creators.map(\.creatorId))
                creators.append(contentsOf: result.items.filter { seen.insert($0.creatorId).inserted })
                totalCount = result.count
                nextPage = result.nextPage
                if result.nextPage == nil || result.items.isEmpty {
                    endReached = true
                }
            }
        }
    }
}

// MARK: - FANBOX 创作者主页

@MainActor
struct FanboxCreatorScreen: View {
    let creatorId: String

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors

    @State private var creator: FanboxCreator?
    @State private var plans: [FanboxPlan] = []
    @State private var featuredTags: [FanboxTag] = []
    @State private var sort = 0
    @State private var posts: [FanboxPost] = []
    @State private var pageUrls: [String] = []
    @State private var pageIndex = 0
    @State private var loading = true
    @State private var postsLoading = false
    @State private var loadingMore = false
    @State private var error: String?
    @State private var tailError: String?
    @State private var endReached = false
    @State private var attempt = 0
    @State private var generation: UInt64 = 0
    @State private var scrollOffset: CGFloat = 0

    private var sortName: String {
        sort == 0 ? "newest" : "oldest"
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    if loading && creator == nil {
                        loadingRow
                    }
                    if let error, creator == nil {
                        VStack(spacing: 8) {
                            StateCard(text: error)
                            FlatTextButton(text: I18n.t("重试"), primary: true) {
                                attempt += 1
                            }
                        }
                    }
                    if let creator {
                        creatorSection(creator)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                .padding(.bottom, 32)
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: creator?.name.nonEmpty ?? "FANBOX",
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "arrow.clockwise", label: I18n.t("刷新"), size: 40, iconSize: 17) {
                        attempt += 1
                    }
                    .disabled(loading || postsLoading)
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: "\(creatorId)|\(sort)|\(attempt)") {
            await loadAll()
        }
    }

    private var loadingRow: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text(I18n.t("正在加载…"))
                .font(.system(size: 12))
                .foregroundStyle(colors.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    @ViewBuilder
    private func creatorSection(_ creator: FanboxCreator) -> some View {
        FanboxCreatorHeader(creator: creator) { link in
            openFanboxExternal(link)
        }
        if creator.isStopped {
            Text(I18n.t("这个创作者的页面已停止公开，仅赞助者可见喵"))
                .font(.system(size: 11))
                .foregroundStyle(colors.onSurfaceVariant)
                .padding(.horizontal, 4)
        }
        if !plans.isEmpty {
            HStack(spacing: 8) {
                SmallTitle(text: I18n.t("方案"))
                FlatTextButton(text: I18n.t("加入会员 / 订阅"), primary: true) {
                    openFanboxExternal(FanboxUrls.plansWebUrl(creatorId))
                }
            }
            ForEach(plans) { plan in
                FanboxPlanCard(plan: plan) {
                    openFanboxExternal(FanboxUrls.planWebUrl(creatorId: creatorId, planId: plan.id))
                }
            }
        }
        if !featuredTags.isEmpty {
            SmallTitle(text: I18n.t("推荐标签"))
            FanboxChipFlow(horizontalInset: 32) {
                ForEach(featuredTags) { tag in
                    FanboxChip(text: "#\(tag.tag) \(tag.count)") {
                        router.push(.fanboxTag(tag.tag))
                    }
                }
            }
        }
        HStack(spacing: 8) {
            SmallTitle(text: I18n.t("投稿"))
            FanboxChip(text: I18n.t("最新"), selected: sort == 0) {
                if sort != 0 { sort = 0 }
            }
            FanboxChip(text: I18n.t("最早"), selected: sort == 1) {
                if sort != 1 { sort = 1 }
            }
        }
        ForEach(posts) { post in
            FanboxPostCard(post: post) {
                router.push(.fanboxPost(post.id, post.title))
            }
        }
        if postsLoading && posts.isEmpty {
            HStack(spacing: 8) {
                ProgressView()
                Text(I18n.t("正在加载…"))
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        } else if !posts.isEmpty || tailError != nil {
            FanboxListTail(
                loadingMore: loadingMore,
                endReached: endReached,
                endText: posts.isEmpty ? I18n.t("还没有发表任何投稿") : I18n.t("没有更多投稿了"),
                error: tailError,
                onMore: loadMore
            )
        } else if !postsLoading, tailError == nil {
            FanboxListTail(
                loadingMore: false,
                endReached: true,
                endText: I18n.t("还没有发表任何投稿"),
                error: nil,
                onMore: {}
            )
        }
    }

    private func loadAll() async {
        generation &+= 1
        let token = generation
        loading = creator == nil
        postsLoading = true
        error = nil
        tailError = nil
        loadingMore = false
        posts = []
        pageUrls = []
        pageIndex = 0
        endReached = false
        let service = FanboxService.shared
        let activeSort = sortName
        do {
            async let creatorRequest = service.creator(creatorId: creatorId)
            async let plansRequest = service.plans(creatorId: creatorId)
            async let tagsRequest = service.featuredTags(creatorId: creatorId)
            async let pagesRequest = service.creatorPostPages(creatorId: creatorId, sort: activeSort)
            let loaded = try await creatorRequest
            guard !Task.isCancelled, token == generation else { return }
            creator = loaded
            loading = false
            let loadedPlans = (try? await plansRequest) ?? []
            let loadedTags = (try? await tagsRequest) ?? []
            let urls = (try? await pagesRequest) ?? []
            guard !Task.isCancelled, token == generation else { return }
            plans = loadedPlans
            featuredTags = loadedTags
            if let first = urls.first {
                pageUrls = urls
                do {
                    let page = try await service.postsByUrl(first)
                    guard !Task.isCancelled, token == generation else { return }
                    posts = page.items
                    pageIndex = 1
                    if page.items.isEmpty || urls.count <= 1 {
                        endReached = true
                    }
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled, token == generation else { return }
                    tailError = FanboxService.message(for: error)
                    endReached = true
                }
            } else {
                do {
                    let page = try await service.creatorPosts(
                        creatorId: creatorId,
                        limit: 10,
                        sort: activeSort,
                        withPinned: true
                    )
                    guard !Task.isCancelled, token == generation else { return }
                    posts = page.items
                    pageIndex = 1
                    endReached = true
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled, token == generation else { return }
                    tailError = FanboxService.message(for: error)
                    endReached = true
                }
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, token == generation else { return }
            creator = nil
            self.error = FanboxService.message(for: error)
            loading = false
            postsLoading = false
            return
        }
        guard token == generation else { return }
        loading = false
        postsLoading = false
    }

    private func loadMore() {
        guard !loading, !postsLoading, !loadingMore, !endReached else { return }
        guard pageIndex < pageUrls.count else {
            endReached = true
            return
        }
        let token = generation
        loadingMore = true
        tailError = nil
        let url = pageUrls[pageIndex]
        Task { @MainActor in
            defer { if token == generation { loadingMore = false } }
            var failure: String?
            var pageResult: FanboxPostPage?
            do {
                pageResult = try await FanboxService.shared.postsByUrl(url)
            } catch is CancellationError {
                return
            } catch {
                failure = FanboxService.message(for: error)
            }
            guard !Task.isCancelled, token == generation else { return }
            if let failure {
                tailError = failure
            } else if let result = pageResult {
                var seen = Set(posts.map(\.id))
                posts.append(contentsOf: result.items.filter { seen.insert($0.id).inserted })
                pageIndex += 1
                if result.items.isEmpty || pageIndex >= pageUrls.count {
                    endReached = true
                }
            }
        }
    }
}

// MARK: - FANBOX 标签页

@MainActor
struct FanboxTagScreen: View {
    let tag: String

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors

    @State private var posts: [FanboxPost] = []
    @State private var nextUrl: String?
    @State private var totalCount = 0
    @State private var loading = true
    @State private var loadingMore = false
    @State private var error: String?
    @State private var tailError: String?
    @State private var endReached = false
    @State private var attempt = 0
    @State private var generation: UInt64 = 0
    @State private var scrollOffset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    if loading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(I18n.t("正在加载…"))
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                    }
                    if let error, !loading {
                        VStack(spacing: 8) {
                            StateCard(text: error)
                            FlatTextButton(text: I18n.t("重试"), primary: true) {
                                attempt += 1
                            }
                        }
                    }
                    if !loading, error == nil {
                        Text(I18n.f(
                            "在所有创作者的投稿中，找到了 {0} 条添加了「#{1}」标签的投稿",
                            String(totalCount),
                            tag
                        ))
                        .font(.system(size: 12.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        if posts.isEmpty, tailError == nil {
                            StateCard(text: I18n.t("这个标签下暂时没有投稿"))
                        } else {
                            ForEach(posts) { post in
                                FanboxPostCard(post: post) {
                                    router.push(.fanboxPost(post.id, post.title))
                                }
                            }
                            FanboxListTail(
                                loadingMore: loadingMore,
                                endReached: endReached,
                                endText: I18n.t("没有更多投稿了"),
                                error: tailError,
                                onMore: loadMore
                            )
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                .padding(.bottom, 32)
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: "#\(tag)",
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "arrow.clockwise", label: I18n.t("刷新"), size: 40, iconSize: 17) {
                        attempt += 1
                    }
                    .disabled(loading || loadingMore)
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: "\(tag)|\(attempt)") {
            await load()
        }
    }

    private func applyNext(_ raw: String?) {
        if let raw, !raw.isEmpty {
            nextUrl = FanboxUrls.nextTagged(raw)
            if nextUrl == nil { endReached = true }
        } else {
            nextUrl = nil
            endReached = true
        }
    }

    private func load() async {
        generation &+= 1
        let token = generation
        loading = true
        error = nil
        tailError = nil
        loadingMore = false
        posts = []
        nextUrl = nil
        endReached = false
        totalCount = 0
        do {
            let page = try await FanboxService.shared.taggedPosts(tag: tag)
            guard !Task.isCancelled, token == generation else { return }
            posts = page.items
            totalCount = page.count
            applyNext(page.nextUrl)
            if page.items.isEmpty { endReached = true }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, token == generation else { return }
            self.error = FanboxService.message(for: error)
        }
        guard token == generation else { return }
        loading = false
    }

    private func loadMore() {
        guard let cursor = nextUrl, !loading, !loadingMore, !endReached else { return }
        let token = generation
        loadingMore = true
        tailError = nil
        Task { @MainActor in
            defer { if token == generation { loadingMore = false } }
            var failure: String?
            var pageResult: FanboxPostPage?
            do {
                pageResult = try await FanboxService.shared.taggedNext(cursor)
            } catch is CancellationError {
                return
            } catch {
                failure = FanboxService.message(for: error)
            }
            guard !Task.isCancelled, token == generation else { return }
            if let failure {
                tailError = failure
            } else if let result = pageResult {
                var seen = Set(posts.map(\.id))
                posts.append(contentsOf: result.items.filter { seen.insert($0.id).inserted })
                applyNext(result.nextUrl)
                if result.items.isEmpty { endReached = true }
            }
        }
    }
}

// MARK: - FANBOX 我关注的作者

@MainActor
struct FanboxFollowingScreen: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.pexiovColors) private var colors

    @State private var creators: [FanboxCreator] = []
    @State private var loading = true
    @State private var error: String?
    @State private var attempt = 0
    @State private var ownerSeen: Int64 = 0
    @State private var scrollOffset: CGFloat = 0

    private var loggedIn: Bool {
        auth.isLoggedIn && auth.userId > 0
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    if !loggedIn {
                        StateCard(text: I18n.t("登录 pixiv 后，这里会列出你在 pixiv 关注的、开了 FANBOX 的作者喵"))
                        FlatTextButton(text: I18n.t("登录"), primary: true) {
                            router.push(.login)
                        }
                        .frame(maxWidth: .infinity)
                    } else if loading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(I18n.t("正在加载…"))
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                    } else if let error {
                        VStack(spacing: 8) {
                            StateCard(text: error)
                            FlatTextButton(text: I18n.t("重试"), primary: true) {
                                attempt += 1
                            }
                        }
                    } else if creators.isEmpty {
                        StateCard(text: I18n.t("你关注的作者里还没有开 FANBOX 的喵"))
                    } else {
                        ForEach(creators) { creator in
                            FanboxCreatorRow(creator: creator) {
                                router.push(.fanboxCreator(creator.creatorId))
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                .padding(.bottom, 32)
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: I18n.t("我关注的作者"),
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "arrow.clockwise", label: I18n.t("刷新"), size: 40, iconSize: 17) {
                        attempt += 1
                    }
                    .disabled(loading)
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: "\(loggedIn)|\(auth.userId)|\(attempt)") {
            let uid = loggedIn ? auth.userId : 0
            if ownerSeen != uid {
                ownerSeen = uid
                creators = []
                error = nil
                loading = loggedIn
            }
            await load()
        }
    }

    private func load() async {
        error = nil
        guard loggedIn else {
            creators = []
            loading = false
            return
        }
        loading = true
        creators = []
        do {
            let force = attempt > 0
            let result = try await FanboxService.shared.followingCreators(force: force)
            guard !Task.isCancelled else { return }
            creators = result
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            self.error = FanboxService.message(for: error)
        }
        loading = false
    }
}

// MARK: - FANBOX 投稿详情

@MainActor
struct FanboxPostScreen: View {
    let postId: String
    let initialTitle: String

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @Environment(\.pexMetrics) private var metrics

    @State private var detail: FanboxPostDetail?
    @State private var loading = true
    @State private var error: String?
    @State private var attempt = 0
    @State private var translating = false
    @State private var showTranslated = false
    @State private var translatedTitle: String?
    @State private var translatedExcerpt: String?
    @State private var translatedBlocks: [Int: String] = [:]
    @State private var translationNotice: String?
    @State private var loadGeneration: UInt64 = 0
    @State private var translationTask: Task<Void, Never>?
    @State private var scrollOffset: CGFloat = 0

    init(postId: String, initialTitle: String = "") {
        self.postId = postId
        self.initialTitle = initialTitle
    }

    private var navigationTitle: String {
        if let detail, !detail.title.isEmpty { return detail.title }
        if !initialTitle.isEmpty { return initialTitle }
        return I18n.t("FANBOX 投稿")
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollOffsetReporter()
                    if loading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(I18n.t("正在加载…"))
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                    } else if let error {
                        VStack(spacing: 8) {
                            StateCard(text: error)
                            FlatTextButton(text: I18n.t("重试"), primary: true) {
                                attempt += 1
                            }
                        }
                    } else if let detail {
                        postContent(detail)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                .padding(.bottom, 32)
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: navigationTitle,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "link", label: I18n.t("在浏览器打开"), size: 40, iconSize: 17) {
                        openFanboxExternal(FanboxUrls.postWebUrl(postId))
                    }
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: "\(postId)|\(attempt)") {
            await load()
        }
        .onDisappear {
            translationTask?.cancel()
            translationTask = nil
        }
    }

    private func canTranslate(_ detail: FanboxPostDetail) -> Bool {
        guard !detail.isRestricted else { return false }
        return fanboxTranslatable(detail.title)
            || fanboxTranslatable(detail.excerpt)
            || detail.blocks.contains { fanboxTranslatable($0.text) }
    }

    @ViewBuilder
    private func postContent(_ detail: FanboxPostDetail) -> some View {
        let shownTitle: String = {
            if showTranslated, let translatedTitle, !translatedTitle.isEmpty { return translatedTitle }
            return detail.title
        }()
        NexioCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Text(shownTitle)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if canTranslate(detail) {
                        let translatedOnce = translatedTitle != nil || translatedExcerpt != nil || !translatedBlocks.isEmpty
                        FanboxChip(
                            text: translating
                                ? "\(I18n.t("翻译中"))…"
                                : (translatedOnce ? (showTranslated ? I18n.t("看原文") : I18n.t("看译文")) : I18n.t("翻译")),
                            selected: showTranslated
                        ) {
                            translatePost(detail)
                        }
                    }
                }
                HStack(spacing: 8) {
                    FanboxImage(url: detail.authorIconUrl, maxPixel: 160)
                        .frame(width: 32, height: 32)
                        .clipShape(Circle())
                    Button {
                        if !detail.creatorId.isEmpty {
                            Haptics.shared.impact(.light)
                            router.push(.fanboxCreator(detail.creatorId))
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(detail.authorName.isEmpty ? "@\(detail.creatorId)" : detail.authorName)
                                .font(.system(size: 14))
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(1)
                            let meta = [
                                fanboxDateLabel(detail.publishedAt),
                                fanboxFeeLabel(detail.feeRequired, restricted: detail.isRestricted),
                                "♥ \(detail.likeCount)",
                                "💬 \(detail.commentCount)",
                                detail.isPinned ? I18n.t("置顶") : "",
                            ].filter { !$0.isEmpty }.joined(separator: " · ")
                            Text(meta)
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(detail.creatorId.isEmpty)
                    if !detail.creatorId.isEmpty {
                        FlatTextButton(text: I18n.t("看主页"), primary: true) {
                            router.push(.fanboxCreator(detail.creatorId))
                        }
                    }
                }
                if !detail.tags.isEmpty {
                    FanboxChipFlow(horizontalInset: 60) {
                        ForEach(detail.tags, id: \.self) { tag in
                            FanboxChip(text: "#\(tag)") {
                                router.push(.fanboxTag(tag))
                            }
                        }
                    }
                }
            }
        }
        if let translationNotice, !translationNotice.isEmpty {
            Text(translationNotice)
                .font(.system(size: 12))
                .foregroundStyle(colors.error)
                .padding(.horizontal, 4)
        }
        if detail.isRestricted || detail.feeRequired > 0 {
            NexioCard(cornerRadius: 18, padding: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(I18n.t("这条投稿是会员限定内容，应用内只显示公开简介；加入会员后就能在浏览器里看全文喵"))
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                    FlatTextButton(text: I18n.t("加入会员查看"), primary: true) {
                        let url = detail.creatorId.isEmpty
                            ? FanboxUrls.postWebUrl(detail.id)
                            : FanboxUrls.plansWebUrl(detail.creatorId)
                        openFanboxExternal(url)
                    }
                }
            }
        }
        if !detail.blocks.isEmpty {
            ForEach(Array(detail.blocks.enumerated()), id: \.offset) { index, source in
                let shownText = showTranslated
                    ? (translatedBlocks[index] ?? source.text)
                    : source.text
                let block = fanboxBlock(source, text: shownText)
                FanboxBlockView(
                    block: block,
                    images: detail.images,
                    files: detail.files,
                    embeds: detail.embeds,
                    onOpenURL: { url in openFanboxExternal(url) },
                    onOpenPost: { id, title in router.push(.fanboxPost(id, title)) },
                    onOpenImage: { image in openImage(image) }
                )
            }
        } else {
            let excerptShown = showTranslated
                ? (translatedExcerpt ?? detail.excerpt)
                : detail.excerpt
            if !excerptShown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(excerptShown)
                    .font(.system(size: 15))
                    .foregroundStyle(colors.onSurface)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !detail.isRestricted && detail.feeRequired == 0 {
                Text(I18n.t("这条投稿没有可显示的正文喵"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
        }
        if !detail.coverImageUrl.isEmpty, !detail.blocks.contains(where: { $0.type == "image" }) {
            FanboxImage(url: detail.coverImageUrl, contentMode: .fill, maxPixel: 1200)
                .frame(width: max(1, metrics.width - 32), height: 220)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        if let prev = detail.prevPost {
            FlatTextButton(text: "\(I18n.t("上一篇")) · \(String(prev.title.prefix(28)))") {
                router.push(.fanboxPost(prev.id, prev.title))
            }
        }
        if let next = detail.nextPost {
            FlatTextButton(text: "\(I18n.t("下一篇")) · \(String(next.title.prefix(28)))") {
                router.push(.fanboxPost(next.id, next.title))
            }
        }
    }

    private func fanboxBlock(_ source: FanboxBlock, text: String) -> FanboxBlock {
        FanboxBlock(
            type: source.type,
            text: text,
            imageId: source.imageId,
            fileId: source.fileId,
            url: source.url,
            urlEmbedId: source.urlEmbedId
        )
    }

    private func load() async {
        loadGeneration &+= 1
        let token = loadGeneration
        translationTask?.cancel()
        translationTask = nil
        loading = true
        error = nil
        translating = false
        showTranslated = false
        translatedTitle = nil
        translatedExcerpt = nil
        translatedBlocks = [:]
        translationNotice = nil
        defer {
            if token == loadGeneration { loading = false }
        }
        do {
            let loaded = try await FanboxService.shared.post(postId: postId)
            guard !Task.isCancelled, token == loadGeneration else { return }
            detail = loaded
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, token == loadGeneration else { return }
            detail = nil
            self.error = FanboxService.message(for: error)
        }
    }

    private func translatePost(_ detail: FanboxPostDetail) {
        guard !translating else { return }
        if translatedTitle != nil || translatedExcerpt != nil || !translatedBlocks.isEmpty {
            showTranslated.toggle()
            return
        }
        translating = true
        translationNotice = nil
        let language = AiSettings.shared.targetLang
        let title = detail.title
        let excerpt = detail.excerpt.trimmingCharacters(in: .whitespacesAndNewlines)
        let blocks = detail.blocks
        let targetPostId = postId
        let generation = loadGeneration
        translationTask?.cancel()
        translationTask = Task { @MainActor in
            defer {
                if generation == loadGeneration, postId == targetPostId {
                    translating = false
                    translationTask = nil
                }
            }
            let translatedTitleValue = await TagAbstractTranslation.translate(text: title, language: language)
            guard !Task.isCancelled, generation == loadGeneration, postId == targetPostId else { return }
            var translatedExcerptValue: String?
            if fanboxTranslatable(excerpt) {
                translatedExcerptValue = await TagAbstractTranslation.translate(text: excerpt, language: language)
                guard !Task.isCancelled, generation == loadGeneration, postId == targetPostId else { return }
            }
            var map: [Int: String] = [:]
            for (index, block) in blocks.enumerated() where fanboxTranslatable(block.text) {
                guard !Task.isCancelled, generation == loadGeneration, postId == targetPostId else { return }
                if let result = await TagAbstractTranslation.translate(text: block.text, language: language) {
                    map[index] = result
                }
            }
            guard !Task.isCancelled, generation == loadGeneration, postId == targetPostId else { return }
            if translatedTitleValue == nil && translatedExcerptValue == nil && map.isEmpty {
                translationNotice = I18n.t("翻译失败，稍后再试喵")
            } else {
                translatedTitle = translatedTitleValue
                translatedExcerpt = translatedExcerptValue
                translatedBlocks = map
                showTranslated = true
            }
        }
    }

    private func openImage(_ image: FanboxPostImage) {
        let ratio = image.width > 0 && image.height > 0
            ? CGFloat(image.width) / CGFloat(image.height)
            : 0.7
        let spec = ViewerSpec(
            urls: [image.url],
            startIndex: 0,
            aspectRatio: ratio,
            thumbs: [image.url],
            illustId: 0,
            isManga: false
        )
        router.push(.viewer(spec))
    }
}

@MainActor
private struct FanboxBlockView: View {
    let block: FanboxBlock
    let images: [String: FanboxPostImage]
    let files: [String: FanboxFile]
    let embeds: [String: FanboxEmbed]
    let onOpenURL: (String) -> Void
    let onOpenPost: (String, String) -> Void
    let onOpenImage: (FanboxPostImage) -> Void

    @Environment(\.pexiovColors) private var colors
    @Environment(\.pexMetrics) private var metrics

    @ViewBuilder
    var body: some View {
        switch block.type {
        case "image":
            if let image = resolvedImage {
                Button {
                    Haptics.shared.impact(.light)
                    onOpenImage(image)
                } label: {
                    FanboxImage(url: image.url, contentMode: .fit, maxPixel: 1200)
                        .frame(width: max(1, metrics.width - 32))
                        .aspectRatio(imageRatio(image), contentMode: .fit)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Text(I18n.t("图片未找到喵"))
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(.vertical, 6)
            }
        case "file":
            if let file = files[block.fileId] {
                Button {
                    Haptics.shared.impact(.light)
                    onOpenURL(file.url)
                } label: {
                    NexioCard(cornerRadius: 16, padding: 12) {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("📎 \(file.name)")
                                    .font(.system(size: 14))
                                    .foregroundStyle(colors.onSurface)
                                    .lineLimit(1)
                                if file.size > 0 {
                                    Text(String(format: "%.1f MB", Double(file.size) / 1_048_576))
                                        .font(.system(size: 11))
                                        .foregroundStyle(colors.onSurfaceVariant)
                                }
                            }
                            Spacer(minLength: 0)
                            Text(I18n.t("打开"))
                                .font(.system(size: 13))
                                .foregroundStyle(colors.primary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        case "url_embed", "url-embed":
            if let embed = embeds[block.urlEmbedId] ?? embeds[block.url] {
                if !embed.postId.isEmpty {
                    Button {
                        Haptics.shared.impact(.light)
                        onOpenPost(embed.postId, embed.postTitle)
                    } label: {
                        NexioCard(cornerRadius: 16, padding: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(I18n.t("引用投稿"))
                                    .font(.system(size: 11))
                                    .foregroundStyle(colors.primary)
                                Text(embed.postTitle.isEmpty ? "#\(embed.postId)" : embed.postTitle)
                                    .font(.system(size: 14))
                                    .foregroundStyle(colors.onSurface)
                                    .lineLimit(2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                } else if !embed.url.isEmpty {
                    externalLink(embed.url)
                } else if !block.url.isEmpty {
                    externalLink(block.url)
                }
            } else if !block.url.isEmpty {
                externalLink(block.url)
            }
        case "header", "h", "heading":
            if !block.text.isEmpty {
                Text(block.text)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        default:
            if !block.text.isEmpty {
                Text(block.text)
                    .font(.system(size: 15))
                    .foregroundStyle(colors.onSurface)
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var resolvedImage: FanboxPostImage? {
        images[block.imageId]
    }

    private func imageRatio(_ image: FanboxPostImage) -> CGFloat {
        guard image.width > 0, image.height > 0 else { return 1 }
        let ratio = CGFloat(image.width) / CGFloat(image.height)
        return min(max(ratio, 0.4), 2.5)
    }

    private func externalLink(_ urlString: String) -> some View {
        Button {
            Haptics.shared.impact(.light)
            onOpenURL(urlString)
        } label: {
            Text("🔗 \(fanboxHostLabel(urlString))")
                .font(.system(size: 13))
                .foregroundStyle(colors.primary)
                .lineLimit(2)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private extension String {
    var nonEmpty: String? {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self
    }
}
