import Foundation
import PexiovCore

enum FanboxServiceError: Error {
    case http(Int)
    case message(String)
}

/// FANBOX 公开接口请求（匿名 JSON，无 Cookie / Authorization）。
/// 关注流沿用 pixiv 关注列表 + `creator.listByIds` 查出开通 FANBOX 的作者。
actor FanboxService {
    static let shared = FanboxService()
    nonisolated static let imageReferer = "https://www.fanbox.cc/"
    nonisolated static let webUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    private let session = AppHTTP.session
    private let cacheInterval: TimeInterval = 600

    private let isoFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private let isoPlain: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private var creatorCacheOwner: Int64 = -1
    private var creatorCacheAt: Date?
    private var creatorCache: [FanboxCreator] = []
    private var feedCacheOwner: Int64 = -1
    private var feedCacheAt: Date?
    private var feedCache: [FanboxPost] = []

    private func get(_ urlString: String) async throws -> Data {
        guard let url = URL(string: urlString) else {
            throw FanboxServiceError.message(L10n.commonInvalidUrl)
        }
        var request = URLRequest(url: url)
        request.setValue(Self.webUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("https://www.fanbox.cc", forHTTPHeaderField: "Origin")
        request.setValue("https://www.fanbox.cc/", forHTTPHeaderField: "Referer")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw FanboxServiceError.http(code)
        }
        return data
    }

    nonisolated static func message(for error: Error) -> String {
        if let serviceError = error as? FanboxServiceError {
            switch serviceError {
            case .http(let code):
                switch code {
                case 400: return L10n.fanboxFanboxCouldNotFindThis
                case 403: return L10n.fanboxFanboxBlockedThisRequestHttp
                case 404: return L10n.fanboxFanboxCouldNotFindThis2
                case 429: return L10n.fanboxFanboxRateLimitedRequestsHttp
                case 500...599: return L10n.fanboxFanboxSneezedHttpTryAgain(String(code))
                default: return L10n.fanboxFanboxApiFailedHttpTry(String(code))
                }
            case .message(let message):
                return message
            }
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotFindHost, .dnsLookupFailed:
                return L10n.fanboxCannotFindFanboxAddressCheck
            case .cannotConnectToHost:
                return L10n.fanboxCannotConnectToFanboxIs
            case .timedOut:
                return L10n.errorConnectionTimedOutTryAnother
            case .secureConnectionFailed, .serverCertificateUntrusted:
                return L10n.errorHandshakeFailedTryAnotherProxy
            case .networkConnectionLost, .notConnectedToInternet:
                return L10n.errorNetworkErrorCheckYourProxy
            default:
                return L10n.errorNetworkErrorCheckYourProxy
            }
        }
        let message = (error as NSError).localizedDescription
        return message.isEmpty ? L10n.errorSomethingWentWrongTryAgain : message
    }

    // MARK: - 公开接口

    func creator(creatorId: String) async throws -> FanboxCreator {
        let data = try await get(FanboxUrls.creator(creatorId))
        guard let creator = FanboxParsers.parseCreator(data) else {
            throw FanboxServiceError.message(L10n.fanboxFanboxCreatorNotFound)
        }
        return creator
    }

    func recommendedCreators(limit: Int = 12) async throws -> [FanboxCreator] {
        let data = try await get(FanboxUrls.recommendedCreators(limit: limit))
        return FanboxParsers.parseRecommendedCreators(data)
    }

    func officialPosts(limit: Int = 5) async throws -> [FanboxPost] {
        let data = try await get(FanboxUrls.officialPosts(limit: limit))
        return FanboxParsers.parsePostList(data)?.items ?? []
    }

    func searchCreators(query: String, page: Int = 1) async throws -> FanboxCreatorPage {
        let data = try await get(FanboxUrls.searchCreators(query: query, page: page))
        guard let result = FanboxParsers.parseCreatorSearch(data) else {
            throw FanboxServiceError.message(L10n.fanboxCouldNotParseFanboxCreator)
        }
        return result
    }

    func creatorsByIds(_ userIds: [Int64]) async throws -> [FanboxCreator] {
        guard !userIds.isEmpty else { return [] }
        let data = try await get(FanboxUrls.creatorsByIds(userIds))
        return FanboxParsers.parseCreatorsByIds(data)
    }

    func searchTags(query: String) async throws -> [FanboxTagCount] {
        let data = try await get(FanboxUrls.searchTags(query: query))
        return FanboxParsers.parseTagCounts(data)
    }

    func featuredTags(creatorId: String) async throws -> [FanboxTag] {
        let data = try await get(FanboxUrls.featuredTags(creatorId: creatorId))
        return FanboxParsers.parseFeaturedTags(data)
    }

    func plans(creatorId: String) async throws -> [FanboxPlan] {
        let data = try await get(FanboxUrls.plans(creatorId: creatorId))
        return FanboxParsers.parsePlans(data)
    }

    func creatorPostPages(creatorId: String, sort: String = "newest") async throws -> [String] {
        let data = try await get(FanboxUrls.creatorPostPages(creatorId: creatorId, sort: sort))
        return FanboxParsers.parseCreatorPostPages(data)
    }

    func creatorPosts(
        creatorId: String,
        limit: Int = 10,
        sort: String? = nil,
        withPinned: Bool = false
    ) async throws -> FanboxPostPage {
        let data = try await get(FanboxUrls.creatorPosts(
            creatorId: creatorId,
            limit: limit,
            sort: sort,
            withPinned: withPinned
        ))
        guard let page = FanboxParsers.parsePostList(data) else {
            throw FanboxServiceError.message(L10n.fanboxCouldNotParseFanboxPost)
        }
        return page
    }

    func postsByUrl(_ urlString: String) async throws -> FanboxPostPage {
        guard let safe = FanboxUrls.nextCreatorPage(urlString) else {
            throw FanboxServiceError.message(L10n.fanboxCouldNotParseFanboxPost)
        }
        let data = try await get(safe)
        guard let page = FanboxParsers.parsePostList(data) else {
            throw FanboxServiceError.message(L10n.fanboxCouldNotParseFanboxPost)
        }
        return page
    }

    func taggedPosts(tag: String, limit: Int = 20) async throws -> FanboxPostPage {
        let data = try await get(FanboxUrls.taggedPosts(tag: tag, limit: limit))
        guard let page = FanboxParsers.parsePostList(data) else {
            throw FanboxServiceError.message(L10n.fanboxCouldNotParseFanboxPost)
        }
        return page
    }

    func taggedNext(_ nextUrl: String) async throws -> FanboxPostPage {
        guard let safe = FanboxUrls.nextTagged(nextUrl) else {
            throw FanboxServiceError.message(L10n.fanboxCouldNotParseFanboxPost)
        }
        let data = try await get(safe)
        guard let page = FanboxParsers.parsePostList(data) else {
            throw FanboxServiceError.message(L10n.fanboxCouldNotParseFanboxPost)
        }
        return page
    }

    func post(postId: String) async throws -> FanboxPostDetail {
        let data = try await get(FanboxUrls.post(postId))
        guard let detail = FanboxParsers.parsePostDetail(data) else {
            throw FanboxServiceError.message(L10n.fanboxCouldNotParseFanboxPost2)
        }
        return detail
    }

    // MARK: - 关注

    private func currentOwner() async -> Int64 {
        await MainActor.run {
            let auth = AuthManager.shared
            return auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
        }
    }

    func followingCreators(force: Bool = false) async throws -> [FanboxCreator] {
        let owner = await currentOwner()
        guard owner > 0 else { return [] }
        if !force,
           creatorCacheOwner == owner,
           let at = creatorCacheAt,
           Date().timeIntervalSince(at) < cacheInterval {
            return creatorCache
        }
        let follow = FollowService.shared
        var ordered: [Int64] = []
        var seenIds = Set<Int64>()
        for visibility in [FollowVisibility.public, .private] {
            var offset = 0
            var pages = 0
            while pages < 4 {
                guard !Task.isCancelled, await currentOwner() == owner else { throw CancellationError() }
                let page = try await follow.following(account: owner, visibility: visibility, offset: offset)
                guard !Task.isCancelled, await currentOwner() == owner else { throw CancellationError() }
                for author in page.authors {
                    let id = author.user.userId
                    if seenIds.insert(id).inserted {
                        ordered.append(id)
                    }
                }
                guard let next = page.nextOffset, next != offset else { break }
                offset = next
                pages += 1
            }
        }
        var found: [FanboxCreator] = []
        var seenCreators = Set<String>()
        var index = 0
        while index < ordered.count {
            guard !Task.isCancelled, await currentOwner() == owner else { throw CancellationError() }
            let chunk = Array(ordered[index..<min(index + 50, ordered.count)])
            let result = try await creatorsByIds(chunk)
            guard !Task.isCancelled, await currentOwner() == owner else { throw CancellationError() }
            for creator in result where seenCreators.insert(creator.creatorId).inserted {
                found.append(creator)
            }
            index += 50
        }
        guard !Task.isCancelled, await currentOwner() == owner else { throw CancellationError() }
        creatorCache = found
        creatorCacheOwner = owner
        creatorCacheAt = Date()
        if feedCacheOwner != owner {
            feedCache = []
            feedCacheAt = nil
        }
        return found
    }

    /// 关注作者的最新投稿（每位取最新 4 条，按发布时间倒序）。
    func followingFeed(force: Bool = false) async throws -> [FanboxPost] {
        let owner = await currentOwner()
        guard owner > 0 else { return [] }
        if !force,
           feedCacheOwner == owner,
           let at = feedCacheAt,
           Date().timeIntervalSince(at) < cacheInterval {
            return feedCache
        }
        let creators = try await followingCreators(force: force)
        guard !Task.isCancelled, await currentOwner() == owner else { throw CancellationError() }
        var posts: [FanboxPost] = []
        var index = 0
        while index < creators.count {
            guard !Task.isCancelled, await currentOwner() == owner else { throw CancellationError() }
            let chunk = Array(creators[index..<min(index + 4, creators.count)])
            let results = try await withThrowingTaskGroup(of: [FanboxPost].self) { group in
                for creator in chunk {
                    group.addTask {
                        try await self.creatorPosts(
                            creatorId: creator.creatorId,
                            limit: 4,
                            sort: "newest"
                        ).items
                    }
                }
                var collected: [[FanboxPost]] = []
                for try await items in group {
                    collected.append(items)
                }
                return collected
            }
            guard !Task.isCancelled, await currentOwner() == owner else { throw CancellationError() }
            for items in results {
                posts.append(contentsOf: items)
            }
            index += 4
        }
        guard !Task.isCancelled, await currentOwner() == owner else { throw CancellationError() }
        var seen = Set<String>()
        let unique = posts.filter { seen.insert($0.id).inserted }
        // 排序前一次性解析时间戳，避免比较器内反复解析 ISO8601。
        let scored = unique.map { post in
            (post: post, timestamp: parseDate(post.publishedAt)?.timeIntervalSince1970 ?? 0)
        }
        let sorted = scored.sorted { $0.timestamp > $1.timestamp }.map(\.post)
        feedCache = sorted
        feedCacheOwner = owner
        feedCacheAt = Date()
        return sorted
    }

    private func parseDate(_ raw: String) -> Date? {
        if let date = isoFractional.date(from: raw) { return date }
        return isoPlain.date(from: raw)
    }
}
