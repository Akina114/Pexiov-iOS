import Foundation

/// pixiv 请求地址的纯构建函数（无 UI 依赖，可直接单测）。
/// 与 Android 原版 `data/PixivUrls.kt` 逐条对应。
public enum PixivUrls {
    public static let webBase = "https://www.pixiv.net"
    public static let appApiBase = "https://app-api.pixiv.net"
    public static let recommendedPrefix = "https://app-api.pixiv.net/v1/illust/recommended"
    public static let recommendedMangaPrefix = "https://app-api.pixiv.net/v1/manga/recommended"
    public static let recommendedNovelPrefix = "https://app-api.pixiv.net/v1/novel/recommended"
    public static let recommendedUsersPrefix = "https://app-api.pixiv.net/v1/user/recommended"
    public static let mypixivIllustsPrefix = "https://app-api.pixiv.net/v2/illust/mypixiv"
    public static let mypixivNovelsPrefix = "https://app-api.pixiv.net/v1/novel/mypixiv"

    /// `next_url` 只允许 https + 精确 app-api 主机 + 精确接口路径；拒绝前缀伪装、其它域名、端口与用户信息。
    public static func isSafeAppAPIURL(_ raw: String?, path: String) -> Bool {
        guard let raw,
              let components = URLComponents(string: raw) else { return false }
        return components.scheme?.lowercased() == "https"
            && components.host?.lowercased() == "app-api.pixiv.net"
            && components.user == nil
            && components.password == nil
            && components.port == nil
            && components.path == path
            && components.fragment == nil
    }

    /// 等价于 Java/Kotlin 的 `URLEncoder.encode(query, "UTF-8")`：空格转 `+`，其余非保留字符百分号编码。
    public static func encode(_ query: String) -> String {
        var out = ""
        out.reserveCapacity(query.utf8.count * 3)
        for byte in query.utf8 {
            switch byte {
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x2E, 0x2D, 0x2A, 0x5F:
                out.unicodeScalars.append(UnicodeScalar(byte))
            case 0x20:
                out.append("+")
            default:
                out += String(format: "%%%02X", byte)
            }
        }
        return out
    }

    /// 网页排行：date 为 YYYYMMDD，可翻历史。
    /// 「原创」排行只有 `content=all` 口径（传 `content=illust` 会 404「ランキングが見つかりませんでした」）；
    /// 其余档位仍用 `content=illust`。
    public static func ranking(_ mode: RankingMode, page: Int, date: String?) -> String {
        let datePart = date.map { "&date=\($0)" } ?? ""
        let content = mode == .original ? "all" : "illust"
        return "\(webBase)/ranking.php?mode=\(mode.apiValue)&content=\(content)&p=\(page)\(datePart)&format=json"
    }

    /// R18 排行对应的 app-api 合法档位：day_r18 / week_r18 / day_male_r18 / day_female_r18。
    public static func r18ApiMode(_ mode: RankingMode) -> String {
        switch mode {
        case .weeklyR18: return "week_r18"
        case .maleR18: return "day_male_r18"
        case .femaleR18: return "day_female_r18"
        default: return "day_r18"
        }
    }

    /// R18 排行（app-api）：date 为 YYYYMMDD 时转成 YYYY-MM-DD，其余忽略。
    public static func r18Ranking(_ mode: RankingMode, page: Int, date: String?) -> String {
        let offset = (page - 1) * 30
        var datePart = ""
        if let date, date.count == 8 {
            let d = Array(date)
            datePart = "&date=\(String(d[0..<4]))-\(String(d[4..<6]))-\(String(d[6..<8]))"
        }
        return "\(appApiBase)/v1/illust/ranking?mode=\(r18ApiMode(mode))&filter=for_android&offset=\(offset)\(datePart)"
    }

    /// 推荐首屏固定入口；nextUrl 为响应里的 `next_url`，只接受 app-api 推荐端点，其余回落首屏。
    public static func recommended(_ nextUrl: String? = nil) -> String {
        if let nextUrl, isSafeAppAPIURL(nextUrl, path: "/v1/illust/recommended") {
            return nextUrl
        }
        return "\(appApiBase)/v1/illust/recommended?filter=for_android&include_ranking_illusts=false"
    }

    /// 推荐页 · 漫画：`next_url` 只接受 `/v1/manga/recommended`。
    public static func recommendedManga(_ nextUrl: String? = nil) -> String {
        if let nextUrl, isSafeAppAPIURL(nextUrl, path: "/v1/manga/recommended") { return nextUrl }
        return "\(appApiBase)/v1/manga/recommended?filter=for_android&include_ranking_label=false"
    }

    /// 推荐页 · 小说：`next_url` 只接受 `/v1/novel/recommended`。
    public static func recommendedNovels(_ nextUrl: String? = nil) -> String {
        if let nextUrl, isSafeAppAPIURL(nextUrl, path: "/v1/novel/recommended") { return nextUrl }
        return "\(appApiBase)/v1/novel/recommended?filter=for_android&include_ranking_label=false&include_ranking_novels=false"
    }

    /// 推荐用户（按账号口味，需登录）。
    public static func recommendedUsers(_ nextUrl: String? = nil) -> String {
        if let nextUrl, isSafeAppAPIURL(nextUrl, path: "/v1/user/recommended") { return nextUrl }
        return "\(appApiBase)/v1/user/recommended?filter=for_android"
    }

    /// 好P友（MyPixiv 互关好友）的新作 · 插画漫画。
    public static func mypixivIllusts(_ nextUrl: String? = nil) -> String {
        if let nextUrl, isSafeAppAPIURL(nextUrl, path: "/v2/illust/mypixiv") { return nextUrl }
        return "\(appApiBase)/v2/illust/mypixiv?filter=for_android"
    }

    /// 好P友的新小说。
    public static func mypixivNovels(_ nextUrl: String? = nil) -> String {
        if let nextUrl, isSafeAppAPIURL(nextUrl, path: "/v1/novel/mypixiv") { return nextUrl }
        return "\(appApiBase)/v1/novel/mypixiv?filter=for_android"
    }

    /// 关注者的新小说：`next_url` 只接受 `/v1/novel/follow`。
    public static func followNovels(_ nextUrl: String? = nil) -> String {
        if let nextUrl, isSafeAppAPIURL(nextUrl, path: "/v1/novel/follow") { return nextUrl }
        return "\(appApiBase)/v1/novel/follow?restrict=all"
    }

    /// 最新插画 / 漫画：`contentType` 取 illust 或 manga；`maxId` 是上一批最后一条的 id。
    public static func newIllusts(contentType: String, maxId: Int64? = nil) -> String {
        let tail = maxId.map { $0 > 0 ? "&max_illust_id=\($0)" : "" } ?? ""
        return "\(appApiBase)/v1/illust/new?content_type=\(contentType)&filter=for_android\(tail)"
    }

    /// 最新小说：`maxId` 是上一批最后一条的 id。
    public static func newNovels(maxId: Int64? = nil) -> String {
        let tail = maxId.map { $0 > 0 ? "&max_novel_id=\($0)" : "" } ?? ""
        return "\(appApiBase)/v1/novel/new?filter=for_android\(tail)"
    }

    public static func bookmarks(_ userId: Int64) -> String {
        "\(appApiBase)/v1/user/bookmarks/illust?user_id=\(userId)&restrict=public&filter=for_android"
    }

    /// 小说收藏列表：`restrict` 为 public / private。
    public static func novelBookmarks(_ userId: Int64, restrict: String, nextUrl: String? = nil) -> String {
        if let nextUrl, isSafeAppAPIURL(nextUrl, path: "/v1/user/bookmarks/novel") { return nextUrl }
        return "\(appApiBase)/v1/user/bookmarks/novel?user_id=\(userId)&restrict=\(restrict)&filter=for_android"
    }

    public static func related(_ illustId: Int64) -> String {
        "\(appApiBase)/v2/illust/related?illust_id=\(illustId)&filter=for_android"
    }

    /// 热门标签：`illust` 插画·漫画 / `novel` 小说。
    public static func trendingTags(kind: String = "illust") -> String {
        "\(appApiBase)/v1/trending-tags/\(kind)?filter=for_android"
    }

    /// 标签元信息（网页 `ajax/search/tags/{tag}`）。
    public static func tagInfo(_ tag: String) -> String {
        "\(webBase)/ajax/search/tags/\(encode(tag))"
    }

    /// 默认关键词搜索；`#标签` 走标签完全一致，多个标签空格分隔即同时满足。
    private static func appSearchWord(_ query: String) -> (word: String, target: String) {
        let parsed = SearchQuery.parse(query)
        if parsed.isTagOnly {
            return (parsed.tagWord, "exact_match_for_tags")
        }
        let word = parsed.keywordWord.isEmpty ? parsed.word : parsed.keywordWord
        return (word.isEmpty ? query.trimmingCharacters(in: .whitespacesAndNewlines) : word, "keyword")
    }

    /// 网页接口没有独立的关键词模式：关键词走标题/简介（s_tc），`#标签` 走标签完全一致。
    private static func webSearchWord(_ query: String) -> (word: String, mode: String) {
        let parsed = SearchQuery.parse(query)
        if parsed.isTagOnly {
            return (parsed.tagWord, "s_tag_full")
        }
        let word = parsed.keywordWord.isEmpty ? parsed.word : parsed.keywordWord
        return (word.isEmpty ? query.trimmingCharacters(in: .whitespacesAndNewlines) : word, "s_tc")
    }

    public static func popularPreview(_ query: String) -> String {
        let (word, target) = appSearchWord(query)
        return "\(appApiBase)/v1/search/popular-preview/illust?word=\(encode(word))&search_target=\(target)&filter=for_android"
    }

    /// 小说搜索的 word / search_target：标签走完全一致；关键词/混合走标签部分一致（展开同义词）。
    private static func novelSearchParams(_ query: String) -> (word: String, target: String) {
        let parsed = SearchQuery.parse(query)
        if parsed.isTagOnly {
            return (parsed.tagWord, "exact_match_for_tags")
        }
        let word = parsed.keywordWord.isEmpty ? parsed.word : parsed.keywordWord
        return (word.isEmpty ? query.trimmingCharacters(in: .whitespacesAndNewlines) : word, "partial_match_for_tags")
    }

    /// 小说关键词首屏无结果时，可去掉 search_target 按纯关键词重搜一次；显式 #标签 不降级。
    public static func novelTitleFallback(_ query: String) -> Bool {
        !SearchQuery.parse(query).isTagOnly
    }

    /// 小说热度预览（app-api）：标签封面取热度第一本用，也用于非会员热门首屏。
    public static func popularPreviewNovel(
        _ query: String,
        startDate: String? = nil,
        endDate: String? = nil,
        includeSearchTarget: Bool = true
    ) -> String {
        let (word, target) = novelSearchParams(query)
        let targetPart = includeSearchTarget ? "&search_target=\(target)" : ""
        return "\(appApiBase)/v1/search/popular-preview/novel?word=\(encode(word))\(targetPart)&filter=for_android&include_translated_tag_results=true&merge_plain_keyword_results=true&search_ai_type=0\(dateRange(startKey: "start_date", endKey: "end_date", start: startDate, end: endDate))"
    }

    public static func searchUsers(_ query: String) -> String {
        "\(appApiBase)/v1/search/user?word=\(encode(query))&filter=for_android"
    }

    public static func illustDetail(_ illustId: Int64) -> String {
        "\(webBase)/ajax/illust/\(illustId)"
    }

    public static func userInfo(_ userId: Int64) -> String {
        "\(webBase)/ajax/user/\(userId)?full=1&lang=zh"
    }

    /// 画师全部作品 id（网页 `ajax/user/{id}/profile/all`）。
    public static func userWorkIds(_ userId: Int64) -> String {
        "\(webBase)/ajax/user/\(userId)/profile/all"
    }

    /// 按 id 批量拉作品详情（网页 `ajax/user/{id}/profile/illusts`）。
    public static func userWorks(_ userId: Int64, ids: [Int64]) -> String {
        let query = ids.map { "ids%5B%5D=\($0)" }.joined(separator: "&")
        let prefix = query.isEmpty ? "" : "\(query)&"
        return "\(webBase)/ajax/user/\(userId)/profile/illusts?\(prefix)work_category=illustManga&is_first_page=1"
    }

    /// 登录态搜索接口。sort：0 = 热门、1 = 日期递减、2 = 日期递增。
    /// 第 1 页热度走 popular-preview（该接口不带日期区间，与原版一致）；
    /// 后续页只有会员才走 popular_desc 全量热度，非会员返回 nil 表示「非会员热度已到底」。
    /// 时间范围仅对 `/v1/search/illust` 生效，参数为 start_date / end_date。
    public static func appSearch(
        query: String,
        page: Int,
        sort: Int,
        isPremium: Bool,
        startDate: String? = nil,
        endDate: String? = nil
    ) -> String? {
        if sort == 0 && page == 1 { return popularPreview(query) }
        if sort == 0 && !isPremium { return nil }
        let order: String
        switch sort {
        case 1: order = "date_desc"
        case 2: order = "date_asc"
        default: order = "popular_desc"
        }
        let offset = (page - 1) * 30
        let (word, target) = appSearchWord(query)
        return "\(appApiBase)/v1/search/illust?word=\(encode(word))&sort=\(order)&search_target=\(target)&filter=for_android&offset=\(offset)\(dateRange(startKey: "start_date", endKey: "end_date", start: startDate, end: endDate))"
    }

    /// 网页搜索：每页约 36 条。
    /// sort：0 = 热门、1 = 日期递减、2 = 日期递增（网页 order 为 popular_d / date_d / date）。
    /// onlyR18 对齐网页端 mode=r18（需要网页登录 Cookie）。
    public static func webSearch(
        query: String,
        page: Int,
        sort: Int = 1,
        startDate: String? = nil,
        endDate: String? = nil,
        onlyR18: Bool = false
    ) -> String {
        let (word, mode) = webSearchWord(query)
        let q = encode(word)
        let order: String
        switch sort {
        case 0: order = "popular_d"
        case 2: order = "date"
        default: order = "date_d"
        }
        let contentMode = onlyR18 ? "r18" : "all"
        return "\(webBase)/ajax/search/artworks/\(q)?word=\(q)&order=\(order)&mode=\(contentMode)&p=\(page)&s_mode=\(mode)&type=all&lang=zh\(dateRange(startKey: "scd", endKey: "ecd", start: startDate, end: endDate))"
    }

    /// `&k1=a&k2=b` 形式的日期区间；两端都缺省时返回空串。
    private static func dateRange(startKey: String, endKey: String, start: String?, end: String?) -> String {
        var out = ""
        if let start, !start.isEmpty { out += "&\(startKey)=\(start)" }
        if let end, !end.isEmpty { out += "&\(endKey)=\(end)" }
        return out
    }

    /// 小说搜索（网页，未登录可用）：每页约 30 条；支持排序、时间区间与 onlyR18 网页 mode=r18。
    public static func novelSearch(
        query: String,
        page: Int = 1,
        sort: Int = 1,
        startDate: String? = nil,
        endDate: String? = nil,
        onlyR18: Bool = false
    ) -> String {
        let (word, mode) = webSearchWord(query)
        let q = encode(word)
        let order: String
        switch sort {
        case 0: order = "popular_d"
        case 2: order = "date"
        default: order = "date_d"
        }
        let contentMode = onlyR18 ? "r18" : "all"
        return "\(webBase)/ajax/search/novels/\(q)?word=\(q)&order=\(order)&mode=\(contentMode)&p=\(page)&s_mode=\(mode)\(dateRange(startKey: "scd", endKey: "ecd", start: startDate, end: endDate))"
    }

    /// 小说搜索（app-api，已登录）：支持排序、时间范围、同义词展开与关键词兜底。
    /// `sort == 0` 且非会员：第 1 页热门预览、续页返回 nil（与插画口径一致）。
    public static func appNovelSearch(
        query: String,
        page: Int,
        sort: Int,
        isPremium: Bool,
        startDate: String? = nil,
        endDate: String? = nil,
        includeSearchTarget: Bool = true
    ) -> String? {
        if sort == 0 && !isPremium && page == 1 {
            return popularPreviewNovel(query, startDate: startDate, endDate: endDate, includeSearchTarget: includeSearchTarget)
        }
        if sort == 0 && !isPremium { return nil }
        let order: String
        switch sort {
        case 0: order = "popular_desc"
        case 1: order = "date_desc"
        default: order = "date_asc"
        }
        let offset = (page - 1) * 30
        let offsetPart = offset > 0 ? "&offset=\(offset)" : ""
        let (word, target) = novelSearchParams(query)
        let targetPart = includeSearchTarget ? "&search_target=\(target)" : ""
        return "\(appApiBase)/v1/search/novel?word=\(encode(word))&sort=\(order)\(targetPart)&filter=for_android&include_translated_tag_results=true&merge_plain_keyword_results=true&search_ai_type=0\(offsetPart)\(dateRange(startKey: "start_date", endKey: "end_date", start: startDate, end: endDate))"
    }

    /// 小说详情（网页）：正文在 body.content。
    public static func novelDetail(_ id: Int64) -> String {
        "\(webBase)/ajax/novel/\(id)"
    }

    // ── 网页页面地址（浏览器 / 分享 / Referer 跳转用） ──────────────────────
    public static func artworkPage(_ illustId: Int64) -> String {
        "\(webBase)/artworks/\(illustId)"
    }

    public static func novelPage(_ novelId: Int64) -> String {
        "\(webBase)/novel/show.php?id=\(novelId)"
    }

    public static func userPage(_ userId: Int64) -> String {
        "\(webBase)/users/\(userId)"
    }

    public static let viewingSettingsPage = "\(webBase)/settings/viewing"
    public static let userSelfStatusWeb = "\(webBase)/touch/ajax/user/self/status"
    public static let homeWeb = "\(webBase)/"

    public static func userDetailAPI(_ userId: Int64) -> String {
        "\(appApiBase)/v1/user/detail?user_id=\(userId)&filter=for_android"
    }

    /// 小说正文的 App 内嵌 WebView 接口：R-18 等网页端 `content: null` 的小说走这里。
    public static func appNovelWebview(_ id: Int64) -> String {
        "\(appApiBase)/webview/v2/novel?id=\(id)&font=mincho&font_size=1.0em&line_height=1.8&color=%231F1F1F&background_color=%23FFFFFF&mode=horizontal&theme=light&margin_top=60px&margin_bottom=50px&viewer_version=20221031_ai"
    }

    // ── app-api 动作端点（鉴权头由仓库层补） ───────────────────────────
    public static let bookmarkAdd = "\(appApiBase)/v2/illust/bookmark/add"
    public static let bookmarkDelete = "\(appApiBase)/v1/illust/bookmark/delete"
    public static let novelBookmarkAdd = "\(appApiBase)/v2/novel/bookmark/add"
    public static let novelBookmarkDelete = "\(appApiBase)/v1/novel/bookmark/delete"

    public static func followDetail(_ userId: Int64) -> String {
        "\(appApiBase)/v1/user/follow/detail?user_id=\(userId)"
    }

    public static let followAdd = "\(appApiBase)/v1/user/follow/add"
    public static let followDelete = "\(appApiBase)/v1/user/follow/delete"

    /// 画师插画 / 漫画，带 next_url 续页。
    public static func userIllusts(_ userId: Int64, nextUrl: String? = nil) -> String {
        if let nextUrl, isSafeAppAPIURL(nextUrl, path: "/v1/user/illusts") { return nextUrl }
        return "\(appApiBase)/v1/user/illusts?user_id=\(userId)&filter=for_android&type=illust"
    }

    /// 按 id 批量拉作者小说（网页 `ajax/user/{id}/profile/novels?ids[]=…`）。
    public static func userNovels(_ userId: Int64, ids: [Int64]) -> String {
        let query = ids.map { "ids%5B%5D=\($0)" }.joined(separator: "&")
        return "\(webBase)/ajax/user/\(userId)/profile/novels?\(query)"
    }
}
