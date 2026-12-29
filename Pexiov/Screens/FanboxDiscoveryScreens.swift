import SwiftUI
import UIKit
import PexiovCore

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
                        Text(L10n.fanboxSearchFanboxCreatorsAndTags)
                            .font(.system(size: 13))
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                    if loading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(L10n.commonLoading2)
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    }
                    if let error, !loading {
                        VStack(spacing: 8) {
                            StateCard(text: error)
                            FlatTextButton(text: L10n.commonRetry, primary: true) {
                                doSearch(query)
                            }
                        }
                    }
                    if !loading, error == nil, !tags.isEmpty {
                        SmallTitle(text: L10n.fanboxTags)
                        FanboxChipFlow(horizontalInset: 32) {
                            ForEach(tags.prefix(20)) { tag in
                                FanboxChip(text: "#\(tag.value) \(tag.count)") {
                                    router.push(.fanboxTag(tag.value))
                                }
                            }
                        }
                    }
                    if !loading, error == nil, !creators.isEmpty {
                        SmallTitle(text: "\(L10n.fanboxCreators) · \(totalCount)")
                        ForEach(creators) { creator in
                            FanboxCreatorRow(creator: creator) {
                                router.push(.fanboxCreator(creator.creatorId))
                            }
                        }
                        FanboxListTail(
                            loadingMore: loadingMore,
                            endReached: endReached,
                            endText: L10n.fanboxNoMoreCreators,
                            error: loadMoreError,
                            onMore: loadMore
                        )
                    }
                    if searched, !loading, error == nil, tags.isEmpty, creators.isEmpty {
                        StateCard(text: L10n.fanboxNoMatchingCreatorsOrTags)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                .padding(.bottom, 32)
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: L10n.fanboxSearchFanbox,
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
                TextField(L10n.fanboxSearchCreatorsOrTagsE, text: $input)
                    .font(.system(size: 15))
                    .foregroundStyle(colors.onSurface)
                    .textFieldStyle(.plain)
                    .submitLabel(.search)
                    .onSubmit {
                        doSearch(input)
                    }
                FlatTextButton(text: L10n.commonSearch, primary: true) {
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
                            Text(L10n.commonLoading2)
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                    }
                    if let error, !loading {
                        VStack(spacing: 8) {
                            StateCard(text: error)
                            FlatTextButton(text: L10n.commonRetry, primary: true) {
                                attempt += 1
                            }
                        }
                    }
                    if !loading, error == nil {
                        Text(L10n.fanboxFoundPostsTaggedAcrossAll(totalCount,
                            tag
                        ))
                        .font(.system(size: 12.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        if posts.isEmpty, tailError == nil {
                            StateCard(text: L10n.fanboxNoPostsUnderThisTag)
                        } else {
                            ForEach(posts) { post in
                                FanboxPostCard(post: post) {
                                    router.push(.fanboxPost(post.id, post.title))
                                }
                            }
                            FanboxListTail(
                                loadingMore: loadingMore,
                                endReached: endReached,
                                endText: L10n.fanboxNoMorePosts,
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
                    GlassIconButton(systemName: "arrow.clockwise", label: L10n.commonRefresh, size: 40, iconSize: 17) {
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
