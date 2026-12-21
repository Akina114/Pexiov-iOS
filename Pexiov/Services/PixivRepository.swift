import Foundation
import PexiovCore

/// 走 pixiv 网页版 / app-api 接口（对应 Android 原版 `data/PixivRepository.kt`）。
/// 图片域 i.pximg.net 必须带 Referer（由 ImageLoader / ImageSaver 注入）。
/// JSON 解析、URL 构建、搜索筛选规则在 PexiovCore 的 PixivParsers / PixivUrls / SearchRules。
actor PixivRepository {
    static let shared = PixivRepository()

    private let session = AppHTTP.session
    private let webSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    private var warmUpTask: Task<Void, Never>?

    private static let webUA = AuthCore.userAgentsDesktop
    private static let appUA = AuthCore.appUA

    // MARK: - 排行

    func ranking(mode: RankingMode, page: Int = 1, date: String? = nil) async throws -> [Illust] {
        var request = URLRequest(url: try url(PixivUrls.ranking(mode, page: page, date: date)))
        request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.pixiv.net/", forHTTPHeaderField: "Referer")
        request.setValue("ja,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        try checkOK(response)
        return PixivParsers.parseRankingWeb(String(data: data, encoding: .utf8) ?? "")
    }

    /// R18 排行需要登录态：走 App API。date 为 YYYYMMDD，可翻历史。
    func rankingR18(mode: RankingMode, page: Int = 1, date: String? = nil) async throws -> [Illust] {
        guard let token = await AuthManager.shared.accessToken() else {
            throw PixivError.message(I18n.t("R18 排行需要先登录"))
        }
        var request = URLRequest(url: try url(PixivUrls.r18Ranking(mode, page: page, date: date)))
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw PixivError.message(I18n.f("HTTP {0}（可能需要账号开启 R-18 显示）", String(describing: code)))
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

    private func bookmarkRequest(urlString: String, form: [String: String]) async -> Result<Void, Error> {
        do {
            guard let token = await AuthManager.shared.accessToken() else {
                throw PixivError.message(I18n.t("未登录"))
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
            let text = String(data: data, encoding: .utf8) ?? ""
            let regex = try NSRegularExpression(pattern: #""is_followed"\s*:\s*(true|false)"#)
            let ns = text as NSString
            guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
                  match.numberOfRanges > 1 else { return nil }
            return ns.substring(with: match.range(at: 1)) == "true"
        } catch {
            return nil
        }
    }

    /// 关注 / 取关画师（需要登录）。
    func setFollowing(userId: Int64, follow: Bool) async -> Result<Void, Error> {
        do {
            guard let token = await AuthManager.shared.accessToken() else {
                throw PixivError.message(I18n.t("未登录"))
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
            return RecommendBatch(items: [], nextUrl: nil)
        }
        var request = URLRequest(url: try url(PixivUrls.recommended(nextUrl)))
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw PixivError.message(I18n.f("推荐加载失败 HTTP {0}", String(describing: code)))
        }
        return PixivParsers.parseRecommendBatch(String(data: data, encoding: .utf8) ?? "")
    }

    /// 热门标签用的固定种子（按 pixiv 长期热度挑的，不含 R-18）；trending 不足时补齐一屏。
    static let tagSeeds = [
        "初音ミク", "オリジナル", "ブルーアーカイブ", "原神", "Fate/GrandOrder",
        "女の子", "風景", "東方Project", "ウマ娘", "ポケモン",
        "五等分の花嫁", "アイドルマスター", "アークナイツ", "イラスト", "漫画",
        "創作", "百合", "少女",
    ]

    /// 推荐标签：trending-tags 拿当前热门标签，不足用固定种子补齐到一屏（至少 18 个），
    /// 再并发（最多 4 路）为每个标签取热度最高作品当缩略图；封面命中 10 分钟进程内缓存。
    func recommendedTags(limit: Int = 60) async -> [RecommendedTag] {
        guard let token = await AuthManager.shared.accessToken() else {
            return await fallbackTags(limit: limit)
        }
        var trending: [String] = []
        do {
            var request = URLRequest(url: try url(PixivUrls.trendingTags()))
            request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                trending = PixivParsers.parseTrendingTags(String(data: data, encoding: .utf8) ?? "")
            }
        } catch {
            trending = []
        }
        var merged: [String] = []
        var seen = Set<String>()
        for tag in trending + Self.tagSeeds where seen.insert(tag).inserted {
            merged.append(tag)
        }
        let finalTags = Array(merged.prefix(max(limit, 18)))
        guard !finalTags.isEmpty else { return [] }
        let covers = await fetchTagCovers(finalTags, maxConcurrent: 4)
        return finalTags.map { RecommendedTag(tag: $0, thumbUrl: covers[$0] ?? "", bookmarkCount: 0) }
    }

    /// 给已有标签列表里缺封面的那几项补图（低并发 2 路；供标签墙首屏后延迟补一轮）。
    func fillTagCovers(_ tags: [RecommendedTag]) async -> [RecommendedTag] {
        let missing = tags.filter { $0.thumbUrl.isEmpty }
        guard !missing.isEmpty else { return tags }
        let covers = await fetchTagCovers(missing.map(\.tag), maxConcurrent: 2)
        return tags.map { tag in
            guard tag.thumbUrl.isEmpty, let cover = covers[tag.tag], !cover.isEmpty else { return tag }
            var copy = tag
            copy.thumbUrl = cover
            return copy
        }
    }

    /// 并发拉取标签封面（滑动窗口 maxConcurrent 路）；命中 `TagCoverCache` 直接返回。
    private func fetchTagCovers(_ tags: [String], maxConcurrent: Int) async -> [String: String] {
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
                    if let cached = TagCoverCache.shared.peek(tag, now: now) {
                        return (tag, cached)
                    }
                    let cover = await self.resolveTagCover(tag: tag)
                    if !cover.isEmpty { TagCoverCache.shared.put(tag, url: cover, now: Date()) }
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

    /// 标签封面：用该标签搜索结果的第一张作品缩略图（540px）；失败重试一次（间隔 400ms）。
    private func resolveTagCover(tag: String) async -> String {
        for attempt in 0..<2 {
            do {
                let list = try await searchWeb(query: SearchQuery.tagToken(tag), page: 1)
                if let cover = list.first?.coverUrl, !cover.isEmpty {
                    return cover
                }
            } catch {
                // 失败重试或放弃
            }
            if attempt == 0 {
                try? await Task.sleep(nanoseconds: 400_000_000)
            }
        }
        return ""
    }

    /// 相关推荐：v2/illust/related，无需登录。
    func related(id: Int64) async -> [Illust] {
        do {
            var request = URLRequest(url: try url(PixivUrls.related(id)))
            request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
            request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
            if let token = await AuthManager.shared.accessToken() {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return []
            }
            return PixivParsers.parseAppRanking(String(data: data, encoding: .utf8) ?? "")
        } catch {
            return []
        }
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
        nextUrl: String? = nil
    ) async throws -> RecommendBatch {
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
        if let nextUrl, !nextUrl.isEmpty {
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
        request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            if page > 1 { return RecommendBatch(items: [], nextUrl: nil) }
            throw PixivError.message(I18n.f("搜索失败 HTTP {0}", String(describing: code)))
        }
        return PixivParsers.parseRecommendBatch(String(data: data, encoding: .utf8) ?? "")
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
                nextUrl: cursor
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
        // 单飞：并发调用都等同一次首页请求结束，保证拿到 Cookie 后再发正式请求。
        if let task = warmUpTask {
            await task.value
            return
        }
        let session = webSession
        let task = Task<Void, Never> {
            guard let target = URL(string: "https://www.pixiv.net/") else { return }
            var request = URLRequest(url: target)
            request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
            // 预热只求提前握手，连不上就算了，正式请求会自己重连。
            _ = try? await session.data(for: request)
        }
        warmUpTask = task
        await task.value
    }

    private func webGet(_ urlString: String, language: String = "zh-CN") async throws -> String {
        await warmUp()
        var request = URLRequest(url: try url(urlString))
        request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.pixiv.net/", forHTTPHeaderField: "Referer")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(language, forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await webSession.data(for: request)
        try checkOK(response)
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// 标签元信息（pixpedia 词条）+ 作品总数（网页搜索首屏 total）；封面缺图时退回搜索结果首图。
    func tagInfo(tag: String) async -> TagInfo? {
        let name = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let language = I18n.webAcceptLanguage()
        let info: TagInfo?
        do {
            info = TagInfoParsers.parse(
                try await webGet(PixivUrls.tagInfo(name), language: language),
                fallbackTag: name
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
        if !(await Self.isRealCover(result.coverUrl)) {
            // pixpedia 缺图时给「転送/Redirect」占位图（URL 看不出异常）：退到搜索结果首图
            let fallback = web.map { PixivParsers.parseWebSearch($0).first?.coverUrl ?? "" } ?? ""
            result.coverUrl = fallback
        }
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
        request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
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
        endDate: String? = nil
    ) async throws -> [Illust] {
        PixivParsers.parseWebSearch(
            try await webGet(PixivUrls.webSearch(query: query, page: page, sort: sort, startDate: startDate, endDate: endDate))
        )
    }

    /// 小说搜索（网页，未登录可用）。
    func searchNovels(query: String, page: Int = 1) async throws -> [Novel] {
        NovelParsers.parseSearch(try await webGet(PixivUrls.novelSearch(query: query, page: page)))
    }

    /// 小说详情 + 正文（网页，未登录可用）。
    func novelDetail(id: Int64) async -> Novel? {
        do {
            return NovelParsers.parseDetail(try await webGet(PixivUrls.novelDetail(id)))
        } catch {
            return nil
        }
    }

    /// 作品详情（网页，未登录可用）。
    func illustDetail(id: Int64) async -> Illust? {
        do {
            return PixivParsers.parseWebIllust(
                try await webGet(PixivUrls.illustDetail(id), language: I18n.webAcceptLanguage())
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
        request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw PixivError.message(I18n.f("用户搜索失败 HTTP {0}", String(describing: code)))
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
            request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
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
        guard let token = await AuthManager.shared.accessToken() else { return [] }
        do {
            var request = URLRequest(url: try url(PixivUrls.userIllusts(userId)))
            request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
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
    func fillUserAvatars(_ users: [PixivUser]) async -> [PixivUser] {
        await withTaskGroup(of: (Int, PixivUser).self) { group in
            for (index, user) in users.enumerated() {
                group.addTask { [self] in
                    if !user.avatarUrl.isEmpty { return (index, user) }
                    let avatar = await self.userAvatar(userId: user.userId)
                    var copy = user
                    copy.avatarUrl = avatar
                    return (index, copy)
                }
            }
            var out = [PixivUser?](repeating: nil, count: users.count)
            for await (index, user) in group {
                out[index] = user
            }
            return out.compactMap { $0 }
        }
    }

    /// 未登录也能用的标签墙：固定一批热门标签，并发（最多 4 路）取搜索结果首图当缩略图。
    func fallbackTags(limit: Int) async -> [RecommendedTag] {
        let seeds = Array(Self.tagSeeds.prefix(max(limit, 0)))
        guard !seeds.isEmpty else { return [] }
        return await withTaskGroup(of: (Int, RecommendedTag).self) { group in
            var next = 0
            let workers = min(4, seeds.count)
            func addNext() {
                guard next < seeds.count else { return }
                let index = next
                let tag = seeds[index]
                next += 1
                group.addTask { [self] in
                    let cover: Illust?
                    do {
                        cover = try await self.searchWeb(query: SearchQuery.tagToken(tag), page: 1).first
                    } catch {
                        cover = nil
                    }
                    return (index, RecommendedTag(tag: tag, thumbUrl: cover?.thumbUrl ?? "", bookmarkCount: cover?.bookmarkCount ?? 0))
                }
            }
            for _ in 0..<workers { addNext() }
            var out = [RecommendedTag?](repeating: nil, count: seeds.count)
            while let (index, item) = await group.next() {
                out[index] = item
                addNext()
            }
            return out.compactMap { $0 }
        }
    }

    // MARK: - 工具

    private func url(_ string: String) throws -> URL {
        guard let u = URL(string: string) else {
            throw PixivError.message(I18n.t("地址无效"))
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
