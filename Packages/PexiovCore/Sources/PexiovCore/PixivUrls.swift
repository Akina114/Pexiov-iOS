import Foundation

/// pixiv 请求地址的纯构建函数（无 UI 依赖，可直接单测）。
/// 与 Android 原版 `data/PixivUrls.kt` 逐条对应。
public enum PixivUrls {
    public static let webBase = "https://www.pixiv.net"
    public static let appApiBase = "https://app-api.pixiv.net"
    public static let recommendedPrefix = "https://app-api.pixiv.net/v1/illust/recommended"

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
    public static func ranking(_ mode: RankingMode, page: Int, date: String?) -> String {
        let datePart = date.map { "&date=\($0)" } ?? ""
        return "\(webBase)/ranking.php?mode=\(mode.apiValue)&content=illust&p=\(page)\(datePart)&format=json"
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
        if let nextUrl, nextUrl.hasPrefix(recommendedPrefix) {
            return nextUrl
        }
        return "\(appApiBase)/v1/illust/recommended?filter=for_android&include_ranking_illusts=false"
    }

    public static func bookmarks(_ userId: Int64) -> String {
        "\(appApiBase)/v1/user/bookmarks/illust?user_id=\(userId)&restrict=public&filter=for_android"
    }

    public static func related(_ illustId: Int64) -> String {
        "\(appApiBase)/v2/illust/related?illust_id=\(illustId)&filter=for_android"
    }

    public static func trendingTags() -> String {
        "\(appApiBase)/v1/trending-tags/illust?filter=for_android"
    }

    public static func popularPreview(_ query: String) -> String {
        "\(appApiBase)/v1/search/popular-preview/illust?word=\(encode(query))&search_target=partial_match_for_tags&filter=for_android"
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

    /// 登录态搜索接口。第 1 页热度走 popular-preview；后续页只有会员才走 popular_desc 全量热度，
    /// 非会员返回 nil 表示「非会员热度已到底」。按最新走 date_desc。
    public static func appSearch(query: String, page: Int, popular: Bool, isPremium: Bool) -> String? {
        if popular && page == 1 { return popularPreview(query) }
        if popular && !isPremium { return nil }
        let sort = popular ? "popular_desc" : "date_desc"
        let offset = (page - 1) * 30
        return "\(appApiBase)/v1/search/illust?word=\(encode(query))&sort=\(sort)&search_target=partial_match_for_tags&filter=for_android&offset=\(offset)"
    }

    /// 未登录网页搜索：order 只支持 date_d，每页约 36 条。
    public static func webSearch(query: String, page: Int) -> String {
        let q = encode(query)
        return "\(webBase)/ajax/search/artworks/\(q)?word=\(q)&order=date_d&mode=all&p=\(page)&s_mode=s_tag_full&type=all&lang=zh"
    }

    /// 小说搜索（网页，未登录可用）：每页约 30 条，order 只支持日期序。
    public static func novelSearch(query: String, page: Int = 1) -> String {
        let q = encode(query)
        return "\(webBase)/ajax/search/novels/\(q)?word=\(q)&order=date_d&mode=all&p=\(page)&s_mode=s_tag"
    }

    /// 小说详情（网页）：正文在 body.content。
    public static func novelDetail(_ id: Int64) -> String {
        "\(webBase)/ajax/novel/\(id)"
    }

    // ── app-api 动作端点（鉴权头由仓库层补） ───────────────────────────
    public static let bookmarkAdd = "\(appApiBase)/v2/illust/bookmark/add"
    public static let bookmarkDelete = "\(appApiBase)/v1/illust/bookmark/delete"

    public static func followDetail(_ userId: Int64) -> String {
        "\(appApiBase)/v1/user/follow/detail?user_id=\(userId)"
    }

    public static let followAdd = "\(appApiBase)/v1/user/follow/add"
    public static let followDelete = "\(appApiBase)/v1/user/follow/delete"

    public static func userIllusts(_ userId: Int64) -> String {
        "\(appApiBase)/v1/user/illusts?user_id=\(userId)&filter=for_android&type=illust"
    }
}
