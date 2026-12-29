import Foundation
import PexiovCore

/// 走 pixiv 网页版 / app-api 接口（对应 Android 原版 `data/PixivRepository.kt`）。
/// 图片域 i.pximg.net 必须带 Referer（由 ImageLoader / ImageSaver 注入）。
/// JSON 解析、URL 构建、搜索筛选规则在 PexiovCore 的 PixivParsers / PixivUrls / SearchRules。
actor PixivRepository {
    static let shared = PixivRepository()

    private let session = AppHTTP.session
    /// 网页接口共享 Cookie 会话，仍走同一个 `.pixivAPI` 节流通道。
    private let webSession = AppHTTP.webSession

    private var warmUpTask: Task<Void, Never>?
    private var warmUpStarted = false
    private var tagInfoCache: [String: (TagInfo, Date)] = [:]

    private static let webUA = AuthCore.userAgentsDesktop
    private static let appUA = AuthCore.appUA

    // MARK: - 排行

    func ranking(mode: RankingMode, page: Int = 1, date: String? = nil) async throws -> [Illust] {
        var request = URLRequest(url: try url(PixivUrls.ranking(mode, page: page, date: date)))
        request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.pixiv.net/", forHTTPHeaderField: "Referer")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        try checkOK(response)
        return PixivParsers.parseRankingWeb(String(data: data, encoding: .utf8) ?? "")
    }

    /// R18 排行需要登录态：走 App API。date 为 YYYYMMDD，可翻历史。
    func rankingR18(mode: RankingMode, page: Int = 1, date: String? = nil) async throws -> [Illust] {
        guard let token = await AuthManager.shared.accessToken() else {
            throw PixivError.message(L10n.commonSignInToViewR)
        }
        var request = URLRequest(url: try url(PixivUrls.r18Ranking(mode, page: page, date: date)))
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw PixivError.message(L10n.commonHttpYouMayNeedTo(String(describing: code)))
        }
        return PixivParsers.parseAppRanking(String(data: data, encoding: .utf8) ?? "")
    }

    // MARK: - 收藏 / 关注

    /// 把作品加入账号收藏（public）。
    func addBookmark(id: Int64) async -> Result<Void, Error> {
        await bookmarkRequest(urlString: PixivUrls.bookmarkAdd, form: ["illust_id": String(id), "restrict": "public"])
    }

    func deleteBookmark(id: Int64) async -> Result<Void, Error> {
        await bookmarkRequest(urlString: PixivUrls.bookmarkDelete, form: ["illust_id": String(id)])
    }

    /// 小说收藏（喜欢）：新收藏默认公开（与上游小说收藏一致）。
    func addNovelBookmark(id: Int64, restrict: String = "public") async -> Result<Void, Error> {
        await bookmarkRequest(
            urlString: PixivUrls.novelBookmarkAdd,
            form: ["novel_id": String(id), "restrict": restrict]
        )
    }

    func deleteNovelBookmark(id: Int64) async -> Result<Void, Error> {
        await bookmarkRequest(urlString: PixivUrls.novelBookmarkDelete, form: ["novel_id": String(id)])
    }

    /// 分页读取账号的小说公开 / 私密收藏（最多 10 页）。
    func novelBookmarks(restrict: String) async throws -> [Novel] {
        let uid = await MainActor.run { AuthManager.shared.userId }
        guard uid > 0 else { throw PixivError.message(L10n.commonNotSignedIn) }
        var out: [Novel] = []
        var seen = Set<Int64>()
        var cursor: String?
        for _ in 0..<10 {
            let urlString = PixivUrls.novelBookmarks(uid, restrict: restrict, nextUrl: cursor)
            let batch = NovelParsers.parseAppNovels(try await appGet(urlString))
            for item in batch.items where seen.insert(item.id).inserted {
                out.append(item)
            }
            guard let next = batch.nextUrl,
                  PixivUrls.isSafeAppAPIURL(next, path: "/v1/user/bookmarks/novel"),
                  !batch.items.isEmpty else { break }
            cursor = next
        }
        return out
    }

    private func bookmarkRequest(urlString: String, form: [String: String]) async -> Result<Void, Error> {
        do {
            guard let token = await AuthManager.shared.accessToken() else {
                throw PixivError.message(L10n.commonNotSignedIn)
            }
            var request = URLRequest(url: try url(urlString))
            request.httpMethod = "POST"
            request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(AuthCore.formEncode(form).utf8)
            let (_, response) = try await session.data(for: request)
            try checkOK(response)
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// 是否已关注该画师；未登录或失败返回 nil。
    func isFollowing(userId: Int64) async -> Bool? {
        if userId <= 0 { return nil }
        guard let token = await AuthManager.shared.accessToken() else { return nil }
        do {
            var request = URLRequest(url: try url(PixivUrls.followDetail(userId)))
            request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            return PixivParsers.parseIsFollowing(String(data: data, encoding: .utf8) ?? "")
        } catch {
            return nil
        }
    }

    /// 关注 / 取关画师（需要登录）。
    func setFollowing(userId: Int64, follow: Bool) async -> Result<Void, Error> {
        do {
            guard let token = await AuthManager.shared.accessToken() else {
                throw PixivError.message(L10n.commonNotSignedIn)
            }
            // 实测：v2/user/follow 返回「端点不存在」，关注用 v1/user/follow/add
            let target = follow ? PixivUrls.followAdd : PixivUrls.followDelete
            var request = URLRequest(url: try url(target))
            request.httpMethod = "POST"
            request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let form = ["user_id": String(userId), "restrict": "public"]
            request.httpBody = Data(AuthCore.formEncode(form).utf8)
            let (_, response) = try await session.data(for: request)
            try checkOK(response)
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// 拉取账号公开收藏（单页，够本地合并）。
    func bookmarks() async -> [Illust] {
        guard let token = await AuthManager.shared.accessToken() else { return [] }
        let uid = await AuthManager.shared.userId
        if uid == 0 { return [] }
        do {
            var request = URLRequest(url: try url(PixivUrls.bookmarks(uid)))
            request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return []
            }
            return PixivParsers.parseAppRanking(String(data: data, encoding: .utf8) ?? "")
        } catch {
            return []
        }
    }

    // MARK: - 推荐

    /// 首页推荐：v1/illust/recommended（按账号口味，需要登录）。
    func recommended(nextUrl: String? = nil) async throws -> RecommendBatch {
        guard let token = await AuthManager.shared.accessToken() else {
            let loggedIn = await AuthManager.shared.isLoggedIn
            throw PixivError.message((loggedIn ? L10n.seriesCouldnTVerifyYourSign : L10n.commonSignInExpiredPleaseSign))
        }
        var request = URLRequest(url: try url(PixivUrls.recommended(nextUrl)))
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw PixivError.message(L10n.commonCouldnTLoadRecommendationsHttp(String(describing: code)))
        }
        return PixivParsers.parseRecommendBatch(String(data: data, encoding: .utf8) ?? "")
    }

    /// 推荐页 · 漫画。
    func recommendedManga(nextUrl: String? = nil) async throws -> RecommendBatch {
        PixivParsers.parseRecommendBatch(try await appGet(PixivUrls.recommendedManga(nextUrl)))
    }

    /// 推荐页 · 小说。
    func recommendedNovels(nextUrl: String? = nil) async throws -> NovelBatch {
        NovelParsers.parseAppNovels(try await appGet(PixivUrls.recommendedNovels(nextUrl)))
    }

    /// 推荐用户（登录后按账号口味）。
    func recommendedUsers(nextUrl: String? = nil) async throws -> UserBatch {
        PixivParsers.parseRecommendedUsers(try await appGet(PixivUrls.recommendedUsers(nextUrl)))
    }

    /// 好P友 · 插画漫画。
    func mypixivIllusts(nextUrl: String? = nil) async throws -> RecommendBatch {
        PixivParsers.parseRecommendBatch(try await appGet(PixivUrls.mypixivIllusts(nextUrl)))
    }

    /// 好P友 · 小说。
    func mypixivNovels(nextUrl: String? = nil) async throws -> NovelBatch {
        NovelParsers.parseAppNovels(try await appGet(PixivUrls.mypixivNovels(nextUrl)))
    }

    /// 关注者 · 小说（需登录，游标 next_url）。
    func followNovels(nextUrl: String? = nil) async throws -> NovelBatch {
        NovelParsers.parseAppNovels(try await appGet(PixivUrls.followNovels(nextUrl)))
    }

    /// pixiv 云端小说追更列表：读网页 watchlist 的 watchedSeriesIds，再逐个补系列详情。
    /// 需要应用内网页登录态；应用未登录账号时提示先登录。
    func cloudWatchlist(limit: Int = 100) async throws -> [CloudWatchSeries] {
        let owner = await MainActor.run { AuthManager.shared.isLoggedIn ? AuthManager.shared.userId : 0 }
        guard owner > 0 else { throw PixivError.message(L10n.commonLogInToPixivFirst) }
        let body: String
        do {
            body = try await PixivWebSession.shared.getText(
                "https://www.pixiv.net/ajax/top/novel/watchlist?mode=all&lang=zh",
                referer: "https://www.pixiv.net/following/watchlist/novels",
                accept: "application/json"
            )
        } catch let error as PixivWebError where error.needLogin {
            throw PixivWebError(
                message: L10n.commonCloudFollowingNeedsInApp,
                needLogin: true
            )
        }
        guard let data = body.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PixivError.message(L10n.commonUnexpectedCloudFollowedSeriesResponse)
        }
        if let errorFlag = root["error"] as? Bool, errorFlag {
            throw PixivError.message((root["message"] as? String) ?? L10n.commonFailedToReadCloudFollowed)
        }
        let page = (root["body"] as? [String: Any])?["page"] as? [String: Any] ?? root["page"] as? [String: Any]
        let rawIds = page?["watchedSeriesIds"] as? [Any] ?? []
        var ids: [Int64] = []
        var seen = Set<Int64>()
        for raw in rawIds {
            let value: Int64?
            if let number = raw as? NSNumber { value = number.int64Value }
            else if let text = raw as? String { value = Int64(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
            else { value = nil }
            if let value, value > 0, seen.insert(value).inserted { ids.append(value) }
        }
        struct CloudOutcome: Sendable {
            let offset: Int
            let series: CloudWatchSeries?
            let failure: String?
        }
        let filter = SeriesFilter(mature: true, explicit: true, ai: true)
        let limited = Array(ids.prefix(limit))
        var result: [CloudWatchSeries] = []
        var firstFailure: String?
        var index = 0
        let chunkSize = 6
        while index < limited.count {
            try Task.checkCancellation()
            guard await MainActor.run(body: { AuthManager.shared.userId == owner && AuthManager.shared.isLoggedIn }) else {
                throw CancellationError()
            }
            let chunk = Array(limited[index..<min(index + chunkSize, limited.count)])
            let outcomes = try await withThrowingTaskGroup(of: CloudOutcome.self) { group in
                for (offset, id) in chunk.enumerated() {
                    group.addTask {
                        try Task.checkCancellation()
                        let ref = SeriesRef(id: id, title: "", novel: true)
                        do {
                            let loaded = try await SeriesService.shared.load(account: owner, ref: ref, filter: filter)
                            guard !Task.isCancelled else { throw CancellationError() }
                            let series = CloudWatchSeries(
                                ref: SeriesRef(id: id, title: loaded.ref.title, novel: true),
                                latest: loaded.latest?.summary,
                                authorId: loaded.authorId
                            )
                            return CloudOutcome(offset: offset, series: series, failure: nil)
                        } catch is CancellationError {
                            throw CancellationError()
                        } catch {
                            let message = (error as? PixivWebError)?.message
                                ?? (error as? PixivError)?.message
                                ?? L10n.commonFailedToLoadCloudFollowed
                            return CloudOutcome(offset: offset, series: nil, failure: message)
                        }
                    }
                }
                var rows: [CloudOutcome] = []
                for try await outcome in group {
                    rows.append(outcome)
                }
                return rows
            }
            for outcome in outcomes.sorted(by: { $0.offset < $1.offset }) {
                if let series = outcome.series {
                    result.append(series)
                } else if firstFailure == nil {
                    firstFailure = outcome.failure
                }
            }
            index += chunkSize
        }
        try Task.checkCancellation()
        if let firstFailure {
            throw PixivError.message(firstFailure)
        }
        return result
    }

    /// 最新 · 插画 / 漫画。
    func newIllusts(contentType: String, maxId: Int64? = nil) async throws -> RecommendBatch {
        PixivParsers.parseRecommendBatch(try await appGet(PixivUrls.newIllusts(contentType: contentType, maxId: maxId)))
    }

    /// 最新 · 小说。
    func newNovels(maxId: Int64? = nil) async throws -> NovelBatch {
        NovelParsers.parseAppNovels(try await appGet(PixivUrls.newNovels(maxId: maxId)))
    }

    /// app-api GET：自动补 UA / 语言 / Bearer；没有登录态直接 401。
    private func appGet(_ urlString: String) async throws -> String {
        guard let token = await AuthManager.shared.accessToken() else {
            let loggedIn = await AuthManager.shared.isLoggedIn
            throw PixivError.message((loggedIn ? L10n.seriesCouldnTVerifyYourSign : L10n.commonSignInExpiredPleaseSign))
        }
        await warmUp()
        var request = URLRequest(url: try url(urlString))
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        // 429 由 ThrottledSession 统一冷却并重试（含 Retry-After）。
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw PixivError.http(code) }
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// 热门标签用的固定种子（按 pixiv 长期热度挑的，不含 R-18）；trending 不足时补齐一屏。
    static let tagSeeds = [
        "初音ミク", "オリジナル", "ブルーアーカイブ", "原神", "Fate/GrandOrder",
        "女の子", "風景", "東方Project", "ウマ娘", "ポケモン",
        "五等分の花嫁", "アイドルマスター", "アークナイツ", "イラスト", "漫画",
        "創作", "百合", "少女",
    ]

    static let novelTagSeeds = [
        "オリジナル小説", "短編", "恋愛", "異世界", "ファンタジー",
        "日常", "猫", "百合", "青春", "ホラー", "ミステリー", "SF",
    ]

    /// 推荐标签：trending-tags 拿当前热门标签与预览图，不足用固定种子补齐到一屏（至少 18 个）。
    /// 缺图的标签由页面延迟调用 `fillTagCovers` 补，避免首屏等图。
    func recommendedTags(limit: Int = 60, novel: Bool = false) async -> [RecommendedTag] {
        guard let token = await AuthManager.shared.accessToken() else {
            return await fallbackTags(limit: limit, novel: novel)
        }
        var trending: [String] = []
        var covers: [String: String] = [:]
        do {
            var request = URLRequest(url: try url(PixivUrls.trendingTags(kind: novel ? "novel" : "illust")))
            request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                let previews = PixivParsers.parseTrendingTagPreviews(String(data: data, encoding: .utf8) ?? "")
                let settings = await MainActor.run {
                    (SettingsStore.shared.r18Enabled, SettingsStore.shared.r18gEnabled)
                }
                trending = previews.map(\.tag)
                for preview in previews where Self.ratingAllowed(preview.rating, r18: settings.0, r18g: settings.1) {
                    if !preview.thumbUrl.isEmpty { covers[preview.tag] = preview.thumbUrl }
                }
            }
        } catch {
            trending = []
        }
        var merged: [String] = []
        var seen = Set<String>()
        for tag in trending + (novel ? Self.novelTagSeeds : Self.tagSeeds) where seen.insert(tag).inserted {
            merged.append(tag)
        }
        let finalTags = Array(merged.prefix(max(limit, 18)))
        // 首屏优先用 trending 接口自带的图；缺图的标签由页面延迟补，避免白屏十几秒。
        return finalTags.map { RecommendedTag(tag: $0, thumbUrl: covers[$0] ?? "", bookmarkCount: 0) }
    }

    /// 单个标签封面（缓存命中直接返回）；供标签墙逐张渐进补图。
    func tagCover(tag: String, novel: Bool = false) async -> String {
        let key = "\(novel ? "n" : "i"):\(tag)"
        let now = Date()
        if let cached = TagCoverCache.shared.peek(key, now: now) { return cached }
        let cover = await resolveTagCover(tag: tag, novel: novel)
        if !cover.isEmpty { TagCoverCache.shared.put(key, url: cover, now: Date()) }
        return cover
    }

    /// 给已有标签列表里缺封面的那几项补图（低并发 2 路；供标签墙首屏后延迟补一轮）。
    func fillTagCovers(_ tags: [RecommendedTag], novel: Bool = false) async -> [RecommendedTag] {
        let missing = tags.filter { $0.thumbUrl.isEmpty }
        guard !missing.isEmpty else { return tags }
        let covers = await fetchTagCovers(missing.map(\.tag), maxConcurrent: 2, novel: novel)
        return tags.map { tag in
            guard tag.thumbUrl.isEmpty, let cover = covers[tag.tag], !cover.isEmpty else { return tag }
            var copy = tag
            copy.thumbUrl = cover
            return copy
        }
    }

    /// 并发拉取标签封面（滑动窗口 maxConcurrent 路）；命中 `TagCoverCache` 直接返回。
    private func fetchTagCovers(_ tags: [String], maxConcurrent: Int, novel: Bool) async -> [String: String] {
        guard !tags.isEmpty else { return [:] }
        var out: [String: String] = [:]
        let workers = max(1, min(maxConcurrent, tags.count))
        await withTaskGroup(of: (String, String).self) { group in
            var next = 0
            func addNext() {
                guard next < tags.count else { return }
                let tag = tags[next]
                next += 1
                group.addTask { [self] in
                    let now = Date()
                    let key = "\(novel ? "n" : "i"):\(tag)"
                    if let cached = TagCoverCache.shared.peek(key, now: now) {
                        return (tag, cached)
                    }
                    let cover = await self.resolveTagCover(tag: tag, novel: novel)
                    if !cover.isEmpty { TagCoverCache.shared.put(key, url: cover, now: Date()) }
                    return (tag, cover)
                }
            }
            for _ in 0..<workers { addNext() }
            while let (tag, cover) = await group.next() {
                out[tag] = cover
                addNext()
            }
        }
        return out
    }

    /// 标签封面：热门排序第一，且通过当前 R-18 / R-18G 过滤；失败重试一次。
    private func resolveTagCover(tag: String, novel: Bool = false) async -> String {
        let settings = await MainActor.run {
            (SettingsStore.shared.r18Enabled, SettingsStore.shared.r18gEnabled)
        }
        if novel {
            return await novelPopularCover(tag: tag, r18: settings.0, r18g: settings.1) ?? ""
        }
        return await illustPopularCover(tag: tag, r18: settings.0, r18g: settings.1) ?? ""
    }

    private func illustPopularCover(tag: String, r18: Bool, r18g: Bool) async -> String? {
        if await AuthManager.shared.isLoggedIn {
            if let batch = try? await searchFiltered(
                query: SearchQuery.tagToken(tag),
                startPage: 1,
                sort: 0,
                minBookmarks: 0,
                minViews: 0,
                target: 30,
                pageBudget: 1
            ) {
                return batch.items.first { Self.ratingAllowed(Self.ratingOf($0), r18: r18, r18g: r18g) }?.coverUrl
            }
        }
        if let list = try? await searchWeb(query: SearchQuery.tagToken(tag), page: 1, sort: 0) {
            return list.first { Self.ratingAllowed(Self.ratingOf($0), r18: r18, r18g: r18g) }?.coverUrl
        }
        return nil
    }

    private func novelPopularCover(tag: String, r18: Bool, r18g: Bool) async -> String? {
        if let body = try? await appGet(PixivUrls.popularPreviewNovel(SearchQuery.tagToken(tag))) {
            let items = NovelParsers.parseAppNovels(body).items
            if let novel = items.first(where: { Self.ratingAllowed(Self.ratingOfTags($0.tags), r18: r18, r18g: r18g) }) {
                return novel.coverUrl
            }
        }
        if let list = try? await searchNovels(query: SearchQuery.tagToken(tag), page: 1) {
            return list.first { Self.ratingAllowed(Self.ratingOfTags($0.tags), r18: r18, r18g: r18g) }?.coverUrl
        }
        return nil
    }

    nonisolated private static func ratingAllowed(_ rating: Int, r18: Bool, r18g: Bool) -> Bool {
        rating < 1 || (r18 && (rating < 2 || r18g))
    }

    nonisolated private static func ratingOf(_ illust: Illust) -> Int {
        if illust.xRestrict > 0 { return illust.xRestrict }
        if illust.tags.contains(where: { $0.caseInsensitiveCompare("R-18G") == .orderedSame }) { return 2 }
        if illust.tags.contains(where: { $0.caseInsensitiveCompare("R-18") == .orderedSame }) { return 1 }
        return 0
    }

    nonisolated private static func ratingOfTags(_ tags: [String]) -> Int {
        if tags.contains(where: { $0.caseInsensitiveCompare("R-18G") == .orderedSame }) { return 2 }
        if tags.contains(where: { $0.caseInsensitiveCompare("R-18") == .orderedSame }) { return 1 }
        return 0
    }

    /// 相关推荐：v2/illust/related，无需登录。
    func related(id: Int64) async throws -> [Illust] {
        var request = URLRequest(url: try url(PixivUrls.related(id)))
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        if let token = await AuthManager.shared.accessToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw PixivError.http(code) }
        let text = String(data: data, encoding: .utf8) ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PixivError.message(L10n.commonRelatedRecommendationsReturnedEmpty)
        }
        return PixivParsers.parseAppRanking(text)
    }

    // MARK: - 搜索

    /// 排序 sort：0 = 热门（默认）、1 = 日期递减（最新）、2 = 日期递增（最早），可带时间区间。
    func search(
        query: String,
        page: Int = 1,
        sort: Int = 0,
        startDate: String? = nil,
        endDate: String? = nil
    ) async throws -> [Illust] {
        try await searchBatch(
            query: query,
            page: page,
            sort: sort,
            startDate: startDate,
            endDate: endDate
        ).items
    }

    /// 搜索并带回响应里的 `next_url`。nextUrl 非空时直接跟随游标，不按固定 offset 重算。
    func searchBatch(
        query: String,
        page: Int = 1,
        sort: Int = 0,
        startDate: String? = nil,
        endDate: String? = nil,
        nextUrl: String? = nil,
        onlyR18: Bool = false
    ) async throws -> RecommendBatch {
        if onlyR18 {
            guard await AuthManager.shared.isLoggedIn else {
                throw PixivError.message(L10n.commonR18OnlyRequiresLogin)
            }
            guard await PixivWebSession.shared.cookieHeader != nil else {
                throw PixivError.message(L10n.commonR18OnlyRequiresIn)
            }
            let items = try await searchWeb(
                query: query,
                page: page,
                sort: sort,
                startDate: startDate,
                endDate: endDate,
                onlyR18: true
            )
            return RecommendBatch(items: items, nextUrl: nil)
        }
        guard let token = await AuthManager.shared.accessToken() else {
            let items = try await searchWeb(
                query: query,
                page: page,
                sort: sort,
                startDate: startDate,
                endDate: endDate
            )
            return RecommendBatch(items: items, nextUrl: nil)
        }
        let urlString: String?
        if let nextUrl, !nextUrl.isEmpty,
           PixivUrls.isSafeAppAPIURL(nextUrl, path: "/v1/search/illust")
            || PixivUrls.isSafeAppAPIURL(nextUrl, path: "/v1/search/popular-preview/illust") {
            urlString = nextUrl
        } else {
            // 热度翻页前必须拿到新鲜的会员状态；失败时退回本地缓存。
            let premium: Bool
            if sort == 0 && page == 1 {
                if let fresh = await AuthManager.shared.refreshPremiumStatus() {
                    premium = fresh
                } else {
                    premium = await AuthManager.shared.isPremium
                }
            } else {
                premium = await AuthManager.shared.isPremium
            }
            urlString = PixivUrls.appSearch(
                query: query,
                page: page,
                sort: sort,
                isPremium: premium,
                startDate: startDate,
                endDate: endDate
            )
        }
        guard let urlString else { return RecommendBatch(items: [], nextUrl: nil) }
        var request = URLRequest(url: try url(urlString))
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        // 429 由 ThrottledSession 统一冷却并重试（含 Retry-After）。
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            if page > 1 { return RecommendBatch(items: [], nextUrl: nil) }
            throw PixivError.http(code)
        }
        let parsed = PixivParsers.parseRecommendBatch(String(data: data, encoding: .utf8) ?? "")
        let safeNext = parsed.nextUrl.flatMap { next -> String? in
            let ok = PixivUrls.isSafeAppAPIURL(next, path: "/v1/search/illust")
                || PixivUrls.isSafeAppAPIURL(next, path: "/v1/search/popular-preview/illust")
            return ok ? next : nil
        }
        return RecommendBatch(items: parsed.items, nextUrl: safeNext)
    }

    /// 搜索排序 + 本地收藏数 / 浏览量 / 标签过滤；一页凑不够 target 条就继续往后翻（最多 pageBudget 页）。
    /// 会员热度跟随响应 next_url 游标分页，其余按页码 offset 翻页。
    func searchFiltered(
        query: String,
        startPage: Int = 1,
        sort: Int = 0,
        minBookmarks: Int = 0,
        minViews: Int = 0,
        startDate: String? = nil,
        endDate: String? = nil,
        target: Int = 20,
        pageBudget: Int = 6,
        startNextUrl: String? = nil
    ) async throws -> SearchBatch {
        var out: [Illust] = []
        var seen = Set<Int64>()
        var page = startPage
        var end = false
        var used = 0
        var cursor: String? = startNextUrl
        var followCursor = false
        // 混合输入（关键词 + #标签）：服务端按关键词搜，标签在本机逐条过滤。
        let parsed = SearchQuery.parse(query)
        let requiredTags = parsed.isMixed ? parsed.tags : []
        let onlyR18 = await MainActor.run { AuthManager.shared.isLoggedIn && SettingsStore.shared.onlyR18 }
        let budget = SearchRules.pageBudget(
            minBookmarks: minBookmarks,
            minViews: minViews,
            requested: pageBudget,
            hasTagFilter: !requiredTags.isEmpty
        )
        while used < budget {
            // 筛选时一次要翻多页，页间稍作停顿避免连续请求触发限流。
            if used > 0 {
                try? await Task.sleep(for: .milliseconds(120))
            }
            let result = try await searchBatch(
                query: query,
                page: page,
                sort: sort,
                startDate: startDate,
                endDate: endDate,
                nextUrl: cursor,
                onlyR18: onlyR18
            )
            let batch = result.items
            if batch.isEmpty {
                end = true
                break
            }
            SearchRules.appendFiltered(
                &out,
                seen: &seen,
                batch: batch,
                minBookmarks: minBookmarks,
                minViews: minViews,
                requiredTags: requiredTags
            )
            page += 1
            used += 1
            if onlyR18 {
                if SearchRules.isLastPage(batch.count) { end = true }
            } else {
                let loggedIn = await AuthManager.shared.isLoggedIn
                let premium = await AuthManager.shared.isPremium
                followCursor = loggedIn && sort == 0 && premium
                if followCursor {
                    cursor = result.nextUrl
                    if cursor?.isEmpty ?? true { end = true }
                } else {
                    // app-api 30 条一页、网页 36 条一页，不足 20 视为最后一页
                    if SearchRules.isLastPage(batch.count) { end = true }
                    if sort == 0 && loggedIn { end = true }
                }
            }
            if end || out.count >= target { break }
        }
        return SearchBatch(
            items: out,
            nextPage: page,
            endReached: end,
            nextUrl: followCursor ? cursor : nil
        )
    }

    // MARK: - 网页接口（未登录可用）

    private func warmUp() async {
        // 单飞：并发调用只等一次首页请求，最多等 700ms；拿到 Cookie 后后续请求直接复用。
        if warmUpStarted { return }
        warmUpStarted = true
        let session = webSession
        let task = Task<Void, Never> {
            guard let target = URL(string: "https://www.pixiv.net/") else { return }
            var request = URLRequest(url: target)
            request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
            // 预热只求提前握手，连不上就算了，正式请求会自己重连。
            _ = try? await session.data(for: request)
        }
        warmUpTask = task
        // 最多等 700ms，不等待首页请求真正结束；后面拿不到 Cookie 时正式请求自己重连。
        try? await Task.sleep(nanoseconds: 700_000_000)
    }

    private func webGet(
        _ urlString: String,
        language: String = AppHTTP.acceptLanguage,
        allowAnonymousRetry: Bool = true
    ) async throws -> String {
        await warmUp()
        let target = try url(urlString)
        guard target.scheme?.lowercased() == "https",
              let host = target.host?.lowercased(),
              PixivWebSession.isPixivDomain(host) else {
            throw PixivError.message(L10n.commonInvalidUrl)
        }
        var request = URLRequest(url: target)
        request.httpShouldHandleCookies = false
        request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.pixiv.net/", forHTTPHeaderField: "Referer")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(language, forHTTPHeaderField: "Accept-Language")
        var cookieHeader = ""
        if let cookie = await PixivWebSession.shared.cookieHeader(for: target), !cookie.isEmpty {
            cookieHeader = cookie
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        // 429 由 ThrottledSession 统一冷却并重试（含 Retry-After）。
        let (data, response) = try await webSession.data(for: request)
        do {
            try checkOK(response)
            return String(data: data, encoding: .utf8) ?? ""
        } catch PixivError.http(let code) where code == 400 || code == 401 || code == 403 {
            guard allowAnonymousRetry, !cookieHeader.isEmpty else {
                if !allowAnonymousRetry {
                    throw PixivWebError(
                        message: L10n.commonWebLoginExpiredSignIn,
                        needLogin: true
                    )
                }
                throw PixivError.http(code)
            }
            // 本地网页 Cookie 过期时公开接口不应被连累：去掉 Cookie 再请求一次。
            var retry = request
            retry.httpShouldHandleCookies = false
            retry.setValue(nil, forHTTPHeaderField: "Cookie")
            let (retryData, retryResponse) = try await webSession.data(for: retry)
            try checkOK(retryResponse)
            return String(data: retryData, encoding: .utf8) ?? ""
        }
    }

    /// 标签元信息（pixpedia 词条）+ 作品总数（网页搜索首屏 total）；封面缺图时退回搜索结果首图。
    func tagInfo(tag: String) async -> TagInfo? {
        let name = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let resolved = LanguageSettings.shared.currentResolved
        let language = resolved.acceptLanguage
        let infoCacheKey = "\(language)|\(name)"
        if let cached = tagInfoCache[infoCacheKey], Date().timeIntervalSince(cached.1) < 600 {
            return cached.0
        }
        let info: TagInfo?
        do {
            info = TagInfoParsers.parse(
                try await webGet(PixivUrls.tagInfo(name), language: language),
                fallbackTag: name,
                locale: resolved.locale
            )
        } catch {
            return nil
        }
        guard var result = info else { return nil }
        let web = try? await webGet(
            PixivUrls.webSearch(query: SearchQuery.tagToken(name), page: 1),
            language: language
        )
        result.workCount = web.map { PixivParsers.parseWebSearchTotal($0) } ?? 0
        // 标签词条卡不再为封面额外发搜索请求：优先用标签墙已经缓存的封面，其次复用这次
        // 网页搜索首图，避免点进标签时和搜索结果并发把接口打到 429。
        let cacheKey = "i:\(name)"
        if let cached = TagCoverCache.shared.peek(cacheKey, now: Date()) {
            result.coverUrl = cached
        } else if let web {
            let fallback = PixivParsers.parseWebSearch(web).first {
                Self.ratingAllowed(Self.ratingOf($0), r18: true, r18g: true)
            }?.coverUrl ?? ""
            if !fallback.isEmpty { result.coverUrl = fallback }
        }
        if tagInfoCache.count >= 80 { tagInfoCache.removeAll() }
        tagInfoCache[infoCacheKey] = (result, Date())
        return result
    }

    /// 封面是不是真作品图：pixpedia 的 Redirect 占位图固定 256×256、十几 KB；
    /// 真实作品缩略图长边 ≥540。拉前 64KB 解 JPEG 头即可判断，不用整图下载。
    private static func isRealCover(_ urlString: String) async -> Bool {
        guard !urlString.isEmpty, let url = URL(string: urlString) else { return false }
        var request = URLRequest(url: url)
        request.setValue(AuthCore.userAgentsDesktop, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.pixiv.net/", forHTTPHeaderField: "Referer")
        request.setValue("bytes=0-65535", forHTTPHeaderField: "Range")
        guard let (data, response) = try? await AppHTTP.imageSession.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return true
        }
        guard let size = jpegSize(data) else { return true } // 解不出就不误杀
        return max(size.width, size.height) > 300
    }

    /// 从 JPEG 字节里解宽高（SOF0/SOF2 段）；解不出返回 nil。
    private static func jpegSize(_ bytes: Data) -> (width: Int, height: Int)? {
        let data = [UInt8](bytes.prefix(65_536))
        guard data.count >= 4, data[0] == 0xFF, data[1] == 0xD8 else { return nil }
        var i = 2
        while i + 9 < data.count {
            if data[i] != 0xFF { return nil }
            let marker = Int(data[i + 1])
            if marker == 0xC0 || marker == 0xC2 {
                let h = (Int(data[i + 5]) << 8) | Int(data[i + 6])
                let w = (Int(data[i + 7]) << 8) | Int(data[i + 8])
                return (w, h)
            }
            let len = (Int(data[i + 2]) << 8) | Int(data[i + 3])
            i += 2 + len
        }
        return nil
    }

    /// 标签在线联想：`v2/search/autocomplete`。未登录或失败返回 nil（由调用方退回本地候选）。
    func tagSuggestions(word: String) async -> [SuggestedTag]? {
        guard let token = await AuthManager.shared.accessToken() else { return nil }
        guard var comps = URLComponents(string: "https://app-api.pixiv.net/v2/search/autocomplete") else { return nil }
        comps.queryItems = [
            URLQueryItem(name: "merge_plain_keyword_results", value: "true"),
            URLQueryItem(name: "word", value: word),
        ]
        guard let url = comps.url else { return nil }
        var request = URLRequest(url: url)
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            return TagCompletion.parse(String(data: data, encoding: .utf8) ?? "")
        } catch {
            return nil
        }
    }

    /// 网页搜索（未登录可用）：sort 0 = 热门、1 = 日期递减、2 = 日期递增；可带时间区间（scd / ecd）。
    func searchWeb(
        query: String,
        page: Int = 1,
        sort: Int = 1,
        startDate: String? = nil,
        endDate: String? = nil,
        onlyR18: Bool = false
    ) async throws -> [Illust] {
        let body = try await webGet(
            PixivUrls.webSearch(
                query: query,
                page: page,
                sort: sort,
                startDate: startDate,
                endDate: endDate,
                onlyR18: onlyR18
            ),
            allowAnonymousRetry: !onlyR18
        )
        return PixivParsers.parseWebSearch(body)
    }

    /// 小说搜索（旧调用方：标签封面等只要第一页日期序结果）。
    func searchNovels(query: String, page: Int = 1) async throws -> [Novel] {
        try await searchNovelPage(query: query, page: page, sort: 1).items
    }

    /// 网页小说搜索路径：未登录 / onlyR18；支持排序、时间范围和混合 #标签过滤。
    private func searchNovelWeb(
        query: String,
        page: Int,
        sort: Int,
        startDate: String?,
        endDate: String?,
        onlyR18: Bool,
        requiredTags: [String]
    ) async throws -> NovelSearchBatch {
        var out: [Novel] = []
        var seen = Set<Int64>()
        var currentPage = max(page, 1)
        var used = 0
        var end = false
        let budget = requiredTags.isEmpty ? 1 : 4
        while used < budget {
            if used > 0 { try? await Task.sleep(for: .milliseconds(120)) }
            let body = try await webGet(
                PixivUrls.novelSearch(
                    query: query,
                    page: currentPage,
                    sort: sort,
                    startDate: startDate,
                    endDate: endDate,
                    onlyR18: onlyR18
                ),
                allowAnonymousRetry: !onlyR18
            )
            let batch = NovelParsers.parseSearch(body)
            if batch.isEmpty {
                end = true
                break
            }
            SearchRules.appendFilteredNovels(&out, seen: &seen, batch: batch, requiredTags: requiredTags)
            currentPage += 1
            used += 1
            if SearchRules.isLastPage(batch.count) {
                end = true
                break
            }
            if out.count >= 10 { break }
        }
        return NovelSearchBatch(items: out, nextPage: currentPage, endReached: end, nextUrl: nil)
    }

    private func fetchAppNovelPreview(query: String, startDate: String?, endDate: String?) async throws -> NovelBatch {
        let first = NovelParsers.parseAppNovels(
            try await appGet(PixivUrls.popularPreviewNovel(query, startDate: startDate, endDate: endDate, includeSearchTarget: true))
        )
        guard first.items.isEmpty, PixivUrls.novelTitleFallback(query) else { return first }
        return NovelParsers.parseAppNovels(
            try await appGet(PixivUrls.popularPreviewNovel(query, startDate: startDate, endDate: endDate, includeSearchTarget: false))
        )
    }

    private func fetchAppNovelSearch(
        query: String,
        page: Int,
        sort: Int,
        isPremium: Bool,
        startDate: String?,
        endDate: String?
    ) async throws -> NovelBatch {
        guard let firstURL = PixivUrls.appNovelSearch(
            query: query,
            page: page,
            sort: sort,
            isPremium: isPremium,
            startDate: startDate,
            endDate: endDate,
            includeSearchTarget: true
        ) else { return NovelBatch(items: [], nextUrl: nil) }
        let first = NovelParsers.parseAppNovels(try await appGet(firstURL))
        guard first.items.isEmpty, PixivUrls.novelTitleFallback(query),
              let retryURL = PixivUrls.appNovelSearch(
                query: query,
                page: page,
                sort: sort,
                isPremium: isPremium,
                startDate: startDate,
                endDate: endDate,
                includeSearchTarget: false
              ), retryURL != firstURL else {
            return first
        }
        return NovelParsers.parseAppNovels(try await appGet(retryURL))
    }

    /// 小说搜索（排序 / 时间范围 / 同义词与关键词兜底 / 翻页；不含借号热度）。
    func searchNovelPage(
        query: String,
        page: Int = 1,
        sort: Int = 1,
        startDate: String? = nil,
        endDate: String? = nil,
        startNextUrl: String? = nil
    ) async throws -> NovelSearchBatch {
        let parsed = SearchQuery.parse(query)
        let requiredTags = parsed.isMixed ? parsed.tags : []
        let onlyR18 = await MainActor.run { AuthManager.shared.isLoggedIn && SettingsStore.shared.onlyR18 }
        if onlyR18 {
            guard await AuthManager.shared.isLoggedIn else {
                throw PixivError.message(L10n.commonR18OnlyRequiresLogin)
            }
            guard await PixivWebSession.shared.cookieHeader != nil else {
                throw PixivError.message(L10n.commonR18OnlyRequiresIn)
            }
            return try await searchNovelWeb(
                query: query, page: page, sort: sort, startDate: startDate, endDate: endDate,
                onlyR18: true, requiredTags: requiredTags
            )
        }
        guard await AuthManager.shared.accessToken() != nil else {
            return try await searchNovelWeb(
                query: query, page: page, sort: sort, startDate: startDate, endDate: endDate,
                onlyR18: false, requiredTags: requiredTags
            )
        }
        var premium = await AuthManager.shared.isPremium
        if sort == 0, page == 1, startNextUrl == nil {
            premium = await AuthManager.shared.refreshPremiumStatus() ?? premium
        }
        // 非会员热度搜索已走完首屏预览，不允许旧 cursor 绕过付费分页限制。
        let nonPremiumPopular = sort == 0 && !premium
        var cursor = nonPremiumPopular ? nil : startNextUrl.flatMap { next -> String? in
            PixivUrls.isSafeAppAPIURL(next, path: "/v1/search/novel") ? next : nil
        }
        var out: [Novel] = []
        var seen = Set<Int64>()
        var currentPage = max(page, 1)
        var used = 0
        var end = false
        var followCursor = false
        let budget = requiredTags.isEmpty ? 1 : 4
        while used < budget {
            if used > 0 { try? await Task.sleep(for: .milliseconds(120)) }
            let batch: NovelBatch
            if let active = cursor {
                followCursor = true
                batch = NovelParsers.parseAppNovels(try await appGet(active))
            } else if nonPremiumPopular {
                if page == 1 && used == 0 {
                    batch = try await fetchAppNovelPreview(query: query, startDate: startDate, endDate: endDate)
                } else {
                    end = true
                    break
                }
            } else {
                followCursor = true
                batch = try await fetchAppNovelSearch(
                    query: query, page: currentPage, sort: sort,
                    isPremium: premium, startDate: startDate, endDate: endDate
                )
            }
            if batch.items.isEmpty {
                end = true
                break
            }
            SearchRules.appendFilteredNovels(&out, seen: &seen, batch: batch.items, requiredTags: requiredTags)
            currentPage += 1
            used += 1
            let next = batch.nextUrl.flatMap { nextUrl -> String? in
                PixivUrls.isSafeAppAPIURL(nextUrl, path: "/v1/search/novel") ? nextUrl : nil
            }
            cursor = next
            if nonPremiumPopular {
                end = true
                break
            }
            if !followCursor || next == nil {
                end = true
                break
            }
            if out.count >= 10 { break }
        }
        return NovelSearchBatch(
            items: out,
            nextPage: currentPage,
            endReached: end || cursor == nil,
            nextUrl: nonPremiumPopular ? nil : cursor
        )
    }

    /// 小说详情 + 正文（网页，未登录可用）。
    func novelDetail(id: Int64) async -> Novel? {
        var web: Novel?
        do {
            let html = try await webGet(PixivUrls.novelDetail(id))
            web = NovelParsers.parseDetail(html)
        } catch {
            web = nil
        }
        if let web, !web.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return web
        }
        // 网页版对 R-18 小说返回 content: null；用登录态走 App 内嵌 webview 补正文。
        if await AuthManager.shared.accessToken() != nil {
            do {
                let html = try await appGet(PixivUrls.appNovelWebview(id))
                if let appNovel = NovelParsers.parseWebviewNovel(html, base: web),
                   !appNovel.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return appNovel
                }
            } catch {
                // 未登录 / 账号未开 R-18 时退回网页版结果。
            }
        }
        return web
    }

    /// 作品详情（网页，未登录可用）。
    func illustDetail(id: Int64) async -> Illust? {
        do {
            return PixivParsers.parseWebIllust(
                try await webGet(PixivUrls.illustDetail(id), language: AppHTTP.acceptLanguage)
            )
        } catch {
            return nil
        }
    }

    // MARK: - 画师 / 用户

    /// 用户搜索：网页没有该接口，只能走 app-api（需登录）。
    func searchUsers(query: String) async throws -> [PixivUser] {
        guard let token = await AuthManager.shared.accessToken() else { return [] }
        var request = URLRequest(url: try url(PixivUrls.searchUsers(query)))
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw PixivError.message(L10n.commonUserSearchFailedHttp(String(describing: code)))
        }
        return PixivParsers.parseUserPreviews(String(data: data, encoding: .utf8) ?? "")
    }

    /// 自己的资料：头像、昵称、简介、作品数。未登录或失败返回 nil（对齐原版 myProfile）。
    func myProfile() async -> MyProfile? {
        let loggedIn = await AuthManager.shared.isLoggedIn
        let uid = await AuthManager.shared.userId
        guard loggedIn, uid > 0, let token = await AuthManager.shared.accessToken() else { return nil }
        let fallbackName = await AuthManager.shared.userName
        var info: MyProfile?
        if let url = URL(string: "https://app-api.pixiv.net/v2/user/detail?user_id=\(uid)&filter=for_android") {
            var request = URLRequest(url: url)
            request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
            request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            if let (data, response) = try? await session.data(for: request),
               let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                info = PixivParsers.parseMyProfile(
                    String(data: data, encoding: .utf8) ?? "",
                    fallbackUserId: uid,
                    fallbackName: fallbackName
                )
            }
        }
        var profile = info ?? MyProfile(userId: uid, name: fallbackName)
        if profile.avatarUrl.isEmpty {
            profile.avatarUrl = await fetchAvatarV1(uid: uid, token: token)
        }
        if profile.avatarUrl.isEmpty {
            profile.avatarUrl = await userAvatar(userId: uid)
        }
        if profile.avatarUrl.isEmpty {
            profile.avatarUrl = await AuthManager.shared.userAvatar
        }
        if !profile.avatarUrl.isEmpty {
            await AuthManager.shared.rememberAvatar(uid: uid, url: profile.avatarUrl)
        }
        return profile
    }

    private func fetchAvatarV1(uid: Int64, token: String) async -> String {
        guard let url = URL(string: "https://app-api.pixiv.net/v1/user/detail?user_id=\(uid)&filter=for_android") else {
            return ""
        }
        var request = URLRequest(url: url)
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "" }
        let body = (root["body"] as? [String: Any]) ?? root
        guard let user = body["user"] as? [String: Any],
              let images = user["profile_image_urls"] as? [String: Any] else { return "" }
        if let medium = images["medium"], !(medium is NSNull), let text = medium as? String, !text.isEmpty {
            return text
        }
        if let px = images["px_170x170"], !(px is NSNull), let text = px as? String { return text }
        return ""
    }

    /// 画师主页资料（网页，未登录可用）。
    func userProfile(userId: Int64) async -> UserProfile? {
        do {
            return PixivParsers.parseUserProfile(try await webGet(PixivUrls.userInfo(userId)))
        } catch {
            return nil
        }
    }

    /// 画师的作品列表（app-api，需登录；未登录返回空）。
    func userIllusts(userId: Int64) async -> [Illust] {
        (try? await userIllustsBatch(userId: userId))?.items ?? []
    }

    /// 画师的作品批次：`next_url` 续页，登录后才有。
    func userIllustsBatch(userId: Int64, nextUrl: String? = nil) async throws -> RecommendBatch {
        guard let token = await AuthManager.shared.accessToken() else {
            throw PixivError.http(401)
        }
        var request = URLRequest(url: try url(PixivUrls.userIllusts(userId, nextUrl: nextUrl)))
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw PixivError.http(code) }
        return PixivParsers.parseRecommendBatch(String(data: data, encoding: .utf8) ?? "")
    }

    /// 画师作品索引摘要（网页 profile/all，未登录可用）：插画 + 漫画总数、小说 id。
    func userWorkSummary(userId: Int64) async -> UserWorkSummary? {
        guard userId > 0 else { return nil }
        guard let body = try? await webGet(PixivUrls.userWorkIds(userId), language: AppHTTP.acceptLanguage) else {
            return nil
        }
        return PixivParsers.parseUserWorkSummary(body)
    }

    /// 画师小说批量详情（网页，未登录可用），保持传入 id 顺序；失败抛出，由调用方决定重试。
    func userNovels(userId: Int64, ids: [Int64]) async throws -> [Novel] {
        guard userId > 0, !ids.isEmpty else { return [] }
        let body = try await webGet(
            PixivUrls.userNovels(userId, ids: ids),
            language: AppHTTP.acceptLanguage
        )
        return NovelParsers.parseUserNovels(body, ids: ids).map { novel in
            guard novel.userId == 0 else { return novel }
            var copy = novel
            copy.userId = userId
            return copy
        }
    }

    /// 画师的其他作品（网页，未登录可用）：先拿该作者全部作品 id，再按 id 批量水合。
    func userWorks(userId: Int64, excludeId: Int64 = 0, limit: Int = 12) async -> [Illust] {
        guard userId > 0 else { return [] }
        let ids: [Int64]
        do {
            ids = PixivParsers.parseUserWorkIds(
                try await webGet(PixivUrls.userWorkIds(userId)),
                excludeId: excludeId,
                limit: limit
            )
        } catch {
            return []
        }
        guard !ids.isEmpty else { return [] }
        do {
            let body = try await webGet(PixivUrls.userWorks(userId, ids: ids))
            return PixivParsers.parseUserWorks(body, limit: limit).map { work in
                guard work.userId == 0 else { return work }
                var copy = work
                copy.userId = userId
                return copy
            }
        } catch {
            return []
        }
    }

    /// 单独取画师头像（网页 ajax/user，未登录也能用）。
    func userAvatar(userId: Int64) async -> String {
        if userId <= 0 { return "" }
        do {
            return PixivParsers.parseUserAvatar(try await webGet(PixivUrls.userInfo(userId)))
        } catch {
            return ""
        }
    }

    /// 给用户搜索结果补头像，失败就留空让界面用首字母兜底。
    /// 滑动窗口 2 路：一次只把两张头像排进请求队列，不挡住后续用户操作。
    func fillUserAvatars(_ users: [PixivUser]) async -> [PixivUser] {
        guard !users.isEmpty else { return users }
        let missing = users.indices.filter { users[$0].avatarUrl.isEmpty && users[$0].userId > 0 }
        guard !missing.isEmpty else { return users }
        var out = users
        var next = 0
        await withTaskGroup(of: (Int, String).self) { group in
            func addNext() {
                guard next < missing.count else { return }
                let index = missing[next]
                next += 1
                let userId = users[index].userId
                group.addTask { [self] in
                    (index, await self.userAvatar(userId: userId))
                }
            }
            for _ in 0..<min(2, missing.count) { addNext() }
            while let (index, avatar) = await group.next() {
                if !avatar.isEmpty { out[index].avatarUrl = avatar }
                addNext()
            }
        }
        return out
    }

    /// 未登录也能用的标签墙：只返回固定热门标签名，封面由页面延迟补。
    func fallbackTags(limit: Int, novel: Bool = false) async -> [RecommendedTag] {
        let seeds = (novel ? Self.novelTagSeeds : Self.tagSeeds).prefix(max(limit, 0))
        return seeds.map { RecommendedTag(tag: $0, thumbUrl: "", bookmarkCount: 0) }
    }

    // MARK: - 工具

    private func url(_ string: String) throws -> URL {
        guard let u = URL(string: string) else {
            throw PixivError.message(L10n.commonInvalidUrl)
        }
        return u
    }

    private func checkOK(_ response: URLResponse) throws {
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw PixivError.http(code)
        }
    }
}
