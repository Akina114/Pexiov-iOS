import SwiftUI
import UIKit
import PexiovCore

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
                            FlatTextButton(text: L10n.commonRetry, primary: true) {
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
                    GlassIconButton(systemName: "arrow.clockwise", label: L10n.commonRefresh, size: 40, iconSize: 17) {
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
            Text(L10n.commonLoading2)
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
            Text(L10n.fanboxThisCreatorSPageIs)
                .font(.system(size: 11))
                .foregroundStyle(colors.onSurfaceVariant)
                .padding(.horizontal, 4)
        }
        if !plans.isEmpty {
            HStack(spacing: 8) {
                SmallTitle(text: L10n.fanboxPlans)
                FlatTextButton(text: L10n.fanboxJoinSubscribe, primary: true) {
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
            SmallTitle(text: L10n.fanboxRecommendedTags)
            FanboxChipFlow(horizontalInset: 32) {
                ForEach(featuredTags) { tag in
                    FanboxChip(text: "#\(tag.tag) \(tag.count)") {
                        router.push(.fanboxTag(tag.tag))
                    }
                }
            }
        }
        HStack(spacing: 8) {
            SmallTitle(text: L10n.fanboxPosts)
            FanboxChip(text: L10n.fanboxNewest, selected: sort == 0) {
                if sort != 0 { sort = 0 }
            }
            FanboxChip(text: L10n.fanboxOldest, selected: sort == 1) {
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
                Text(L10n.commonLoading2)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        } else if !posts.isEmpty || tailError != nil {
            FanboxListTail(
                loadingMore: loadingMore,
                endReached: endReached,
                endText: posts.isEmpty ? L10n.fanboxNoPostsYet : L10n.fanboxNoMorePosts,
                error: tailError,
                onMore: loadMore
            )
        } else if !postsLoading, tailError == nil {
            FanboxListTail(
                loadingMore: false,
                endReached: true,
                endText: L10n.fanboxNoPostsYet,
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
        if let detail { return detail.displayTitle }
        if !initialTitle.isEmpty { return initialTitle }
        return L10n.fanboxFanboxPosts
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
                            Text(L10n.commonLoading2)
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                    } else if let error {
                        VStack(spacing: 8) {
                            StateCard(text: error)
                            FlatTextButton(text: L10n.commonRetry, primary: true) {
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
                    GlassIconButton(systemName: "link", label: L10n.commonOpenInBrowser, size: 40, iconSize: 17) {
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
            return detail.displayTitle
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
                                ? "\(L10n.fanboxTranslating)…"
                                : (translatedOnce ? (showTranslated ? L10n.commonOriginal3 : L10n.commonTranslation) : L10n.commonTranslate),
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
                                detail.isPinned ? L10n.fanboxPinned : "",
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
                        FlatTextButton(text: L10n.fanboxViewProfile, primary: true) {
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
                    Text(L10n.fanboxThisPostIsMembersOnly)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                    FlatTextButton(text: L10n.fanboxJoinToView, primary: true) {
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
                Text(L10n.fanboxThisPostHasNoDisplayable)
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
            FlatTextButton(text: "\(L10n.fanboxPrevious) · \(String(prev.displayTitle.prefix(28)))") {
                router.push(.fanboxPost(prev.id, prev.title))
            }
        }
        if let next = detail.nextPost {
            FlatTextButton(text: "\(L10n.fanboxNext) · \(String(next.displayTitle.prefix(28)))") {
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
                translationNotice = L10n.fanboxTranslationFailedTryAgainLater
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
                Text(L10n.fanboxImageNotFound)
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
                            Text(L10n.fanboxOpen)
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
                                Text(L10n.fanboxQuotedPost)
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
