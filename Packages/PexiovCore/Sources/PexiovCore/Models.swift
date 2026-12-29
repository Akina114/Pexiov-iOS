import Foundation

/// 排行榜里的一条作品。字段与 ranking.php?format=json 的 contents 一一对应。
public struct Illust: Codable, Hashable, Sendable, Identifiable {
    public var rank: Int
    public var id: Int64
    public var title: String
    public var userName: String
    public var userId: Int64
    public var tags: [String]
    public var width: Int
    public var height: Int
    public var viewCount: Int
    public var thumbUrl: String
    public var bookmarkCount: Int
    /// 作品类型：0 插画、1 漫画、2 动图（app-api `illustType`）。
    public var type: Int
    /// 总页数，多页漫画 > 1。
    public var pageCount: Int
    /// 点赞数（只有网页 `ajax/illust/{id}` 给，app-api 恒 0）。
    public var likeCount: Int
    /// 发布时间 ISO8601（`createDate`），列表接口不返回时为空。
    public var createDate: String
    /// 年龄分级：0 全年龄、1 R-18、2 R-18G（`xRestrict`）。
    public var xRestrict: Int
    /// AI 生成标记：1 非 AI、2 AI 生成（`aiType`）。
    public var aiType: Int
    /// 作品说明（`illustComment` HTML）。
    public var comment: String
    /// 所属系列 id，无系列为 0。
    public var seriesId: Int64
    /// 系列标题（`seriesNavData.title`）。
    public var seriesTitle: String
    /// 本篇在系列里的序号（从 1 起，0 为未知）。
    public var seriesOrder: Int
    /// 系列内的上一话 / 下一话 id，0 表示没有。
    public var seriesPrevId: Int64
    public var seriesNextId: Int64
    /// 标签译文（标签原名 -> 译文），来自网页详情的 `tags.tags[].translation`。
    public var tagTranslations: [String: String]

    public init(
        rank: Int,
        id: Int64,
        title: String,
        userName: String,
        userId: Int64,
        tags: [String],
        width: Int,
        height: Int,
        viewCount: Int,
        thumbUrl: String,
        bookmarkCount: Int = 0,
        type: Int = 0,
        pageCount: Int = 1,
        xRestrict: Int = 0,
        aiType: Int = 0,
        likeCount: Int = 0,
        createDate: String = "",
        comment: String = "",
        seriesId: Int64 = 0,
        seriesTitle: String = "",
        seriesOrder: Int = 0,
        seriesPrevId: Int64 = 0,
        seriesNextId: Int64 = 0,
        tagTranslations: [String: String] = [:]
    ) {
        self.rank = rank
        self.id = id
        self.title = title
        self.userName = userName
        self.userId = userId
        self.tags = tags
        self.width = width
        self.height = height
        self.viewCount = viewCount
        self.thumbUrl = thumbUrl
        self.bookmarkCount = bookmarkCount
        self.type = type
        self.pageCount = pageCount
        self.likeCount = likeCount
        self.createDate = createDate
        self.xRestrict = xRestrict
        self.aiType = aiType
        self.comment = comment
        self.seriesId = seriesId
        self.seriesTitle = seriesTitle
        self.seriesOrder = seriesOrder
        self.seriesPrevId = seriesPrevId
        self.seriesNextId = seriesNextId
        self.tagTranslations = tagTranslations
    }

    enum CodingKeys: String, CodingKey {
        case rank, id, title, userName, userId, tags, width, height
        case viewCount, thumbUrl, bookmarkCount, type, pageCount, likeCount, createDate
        case xRestrict, aiType, comment, seriesId, seriesTitle, seriesOrder
        case seriesPrevId, seriesNextId, tagTranslations
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rank = try c.decodeIfPresent(Int.self, forKey: .rank) ?? 0
        id = try c.decodeIfPresent(Int64.self, forKey: .id) ?? 0
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        userName = try c.decodeIfPresent(String.self, forKey: .userName) ?? ""
        userId = try c.decodeIfPresent(Int64.self, forKey: .userId) ?? 0
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        width = try c.decodeIfPresent(Int.self, forKey: .width) ?? 0
        height = try c.decodeIfPresent(Int.self, forKey: .height) ?? 0
        viewCount = try c.decodeIfPresent(Int.self, forKey: .viewCount) ?? 0
        thumbUrl = try c.decodeIfPresent(String.self, forKey: .thumbUrl) ?? ""
        bookmarkCount = try c.decodeIfPresent(Int.self, forKey: .bookmarkCount) ?? 0
        type = try c.decodeIfPresent(Int.self, forKey: .type) ?? 0
        pageCount = max(try c.decodeIfPresent(Int.self, forKey: .pageCount) ?? 1, 1)
        likeCount = try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        createDate = try c.decodeIfPresent(String.self, forKey: .createDate) ?? ""
        xRestrict = try c.decodeIfPresent(Int.self, forKey: .xRestrict) ?? 0
        aiType = try c.decodeIfPresent(Int.self, forKey: .aiType) ?? 0
        comment = try c.decodeIfPresent(String.self, forKey: .comment) ?? ""
        seriesId = try c.decodeIfPresent(Int64.self, forKey: .seriesId) ?? 0
        seriesTitle = try c.decodeIfPresent(String.self, forKey: .seriesTitle) ?? ""
        seriesOrder = try c.decodeIfPresent(Int.self, forKey: .seriesOrder) ?? 0
        seriesPrevId = try c.decodeIfPresent(Int64.self, forKey: .seriesPrevId) ?? 0
        seriesNextId = try c.decodeIfPresent(Int64.self, forKey: .seriesNextId) ?? 0
        tagTranslations = try c.decodeIfPresent([String: String].self, forKey: .tagTranslations) ?? [:]
    }

    public var isManga: Bool { type == 1 }
    public var isUgoira: Bool { type == 2 }

    /// 类型文案：插画 / 漫画 / 动图。
    public var typeLabel: String {
        switch type {
        case 1: return L10n.commonManga
        case 2: return L10n.commonUgoira
        default: return L10n.commonIllustration
        }
    }

    /// 发布时间只留日期（`2026-02-08`）。
    public var createDateLabel: String {
        let day = String(createDate.prefix(10))
        return day.count == 10 ? day : ""
    }

    /// 系列行文案：`系列「标题」第 3 话`。
    public var seriesLabel: String? {
        guard seriesId > 0 else { return nil }
        let name = seriesTitle.isEmpty ? L10n.commonSeries2 : seriesTitle
        return seriesOrder > 0
            ? L10n.commonSeriesChapter(name, String(seriesOrder))
            : L10n.commonSeries(name)
    }

    /// 分级角标：R-18 / R-18G，全年龄为 nil。
    public var ratingLabel: String? {
        switch xRestrict {
        case 1: return "R-18"
        case 2: return "R-18G"
        default: return nil
        }
    }

    /// 多页作品角标文案（`3P` / `12P`），单页返回 nil。
    public var pageLabel: String? {
        pageCount > 1 ? "\(pageCount)P" : nil
    }

    /// 多页作品第 `index` 页（0 起）的地址。
    public func pageUrl(_ index: Int, thumb: Bool = false) -> String {
        let base = thumb ? coverUrl : masterUrl
        if index <= 0 || base.isEmpty { return base }
        guard let range = base.range(of: "_p\\d+_", options: .regularExpression) else { return base }
        return base.replacingCharacters(in: range, with: "_p\(index)_")
    }

    /// 列表 / 缩略条用的等比小图：540 长边由服务端缩放，不做裁切。
    public var coverUrl: String {
        if masterUrl.isEmpty { return thumbUrl }
        return masterUrl.replacingOccurrences(of: "/img-master/", with: "/c/540x540_70/img-master/")
    }

    /// 所有页的地址（单页作品只有一个元素）。
    public var pageUrls: [String] {
        (0..<max(pageCount, 1)).map { pageUrl($0) }
    }

    /// 等比完整图（1200px 长边）。
    public var masterUrl: String {
        let parts = thumbUrl.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        let noCrop: String
        if parts.count > 5 && parts[3] == "c" && parts[4].contains("x") {
            noCrop = (Array(parts[0..<3]) + Array(parts[5..<parts.count])).joined(separator: "/")
        } else {
            noCrop = thumbUrl
        }
        var result = noCrop
            .replacingOccurrences(of: "/custom-thumb/", with: "/img-master/")
        if let regex = try? NSRegularExpression(pattern: "_(square|custom)1200(\\.\\w+)$") {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "_master1200$2")
        }
        return result
    }
}

/// 一次推荐批量：本页作品 + 下一页地址（响应 next_url，为空/缺失表示到底）。
public struct RecommendBatch: Hashable, Sendable {
    public var items: [Illust]
    public var nextUrl: String?

    public init(items: [Illust], nextUrl: String?) {
        self.items = items
        self.nextUrl = nextUrl
    }
}

/// 一次小说推荐批量：本页小说 + 下一页地址。
public struct NovelBatch: Hashable, Sendable {
    public var items: [Novel]
    public var nextUrl: String?

    public init(items: [Novel], nextUrl: String?) {
        self.items = items
        self.nextUrl = nextUrl
    }
}

/// 一次小说搜索批量：结果 + 下一页页码 + 是否到底 + app-api 游标。
public struct NovelSearchBatch: Hashable, Sendable {
    public var items: [Novel]
    public var nextPage: Int
    public var endReached: Bool
    public var nextUrl: String?

    public init(items: [Novel], nextPage: Int, endReached: Bool, nextUrl: String? = nil) {
        self.items = items
        self.nextPage = nextPage
        self.endReached = endReached
        self.nextUrl = nextUrl
    }
}

/// 用户预览缩略图：作品封面 + 分级（1 = R-18，2 = R-18G）。
public struct UserPreviewThumb: Codable, Hashable, Sendable {
    public var url: String
    public var rating: Int

    public init(url: String, rating: Int = 0) {
        self.url = url
        self.rating = rating
    }
}

/// 一次用户推荐批量：本页用户 + 下一页地址。
public struct UserBatch: Hashable, Sendable {
    public var items: [PixivUser]
    public var nextUrl: String?

    public init(items: [PixivUser], nextUrl: String?) {
        self.items = items
        self.nextUrl = nextUrl
    }
}

/// 一次搜索批量：结果 + 下一批起始页 + 是否到底 + 会员热度游标下一批地址。
public struct SearchBatch: Hashable, Sendable {
    public var items: [Illust]
    public var nextPage: Int
    public var endReached: Bool
    public var nextUrl: String?

    public init(items: [Illust], nextPage: Int, endReached: Bool, nextUrl: String? = nil) {
        self.items = items
        self.nextPage = nextPage
        self.endReached = endReached
        self.nextUrl = nextUrl
    }
}

/// 热门标签接口自带的预览图与分级。
public struct TrendingTagPreview: Hashable, Sendable {
    public var tag: String
    public var thumbUrl: String
    public var rating: Int

    public init(tag: String, thumbUrl: String, rating: Int) {
        self.tag = tag
        self.thumbUrl = thumbUrl
        self.rating = rating
    }
}

/// 推荐标签：标签名 + 代表缩略图 + 该标签热度最高作品的收藏数。
public struct RecommendedTag: Hashable, Sendable, Identifiable {
    public var tag: String
    public var thumbUrl: String
    public var bookmarkCount: Int

    public var id: String { tag }

    public init(tag: String, thumbUrl: String, bookmarkCount: Int) {
        self.tag = tag
        self.thumbUrl = thumbUrl
        self.bookmarkCount = bookmarkCount
    }
}

/// 排行档位。声明顺序必须与 Android 原版 `RankingMode.entries` 一致（R18 档用于分段控件）。
public enum RankingMode: String, CaseIterable, Codable, Hashable, Sendable {
    case daily
    case weekly
    case monthly
    case rookie
    case original
    case male
    case female
    case dailyR18
    case weeklyR18
    case maleR18
    case femaleR18

    public var apiValue: String {
        switch self {
        case .daily: return "daily"
        case .weekly: return "weekly"
        case .monthly: return "monthly"
        case .rookie: return "rookie"
        case .original: return "original"
        case .male: return "male"
        case .female: return "female"
        case .dailyR18: return "daily_r18"
        case .weeklyR18: return "weekly_r18"
        case .maleR18: return "male_r18"
        case .femaleR18: return "female_r18"
        }
    }

    public var label: String {
        switch self {
        case .daily: return L10n.commonDailyRanking
        case .weekly: return L10n.commonWeeklyRanking
        case .monthly: return L10n.commonMonthlyRanking
        case .rookie: return L10n.commonRookie
        case .original: return L10n.commonOriginal
        case .male: return L10n.commonForMen
        case .female: return L10n.commonForWomen
        case .dailyR18: return L10n.commonDaily
        case .weeklyR18: return L10n.commonWeekly
        case .maleR18: return L10n.commonForMen
        case .femaleR18: return L10n.commonForWomen
        }
    }

    public var r18: Bool {
        switch self {
        case .dailyR18, .weeklyR18, .maleR18, .femaleR18: return true
        default: return false
        }
    }
}

/// 小说正文内嵌插画（`textEmbeddedImages` / `illusts`）。
public struct NovelEmbeddedImage: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var displayUrl: String
    public var originalUrl: String
    public var width: Int
    public var height: Int

    public var aspectRatio: CGFloat {
        width > 0 && height > 0 ? CGFloat(width) / CGFloat(height) : 0.7
    }

    public init(id: String, displayUrl: String, originalUrl: String = "", width: Int = 0, height: Int = 0) {
        self.id = id
        self.displayUrl = displayUrl
        self.originalUrl = originalUrl
        self.width = width
        self.height = height
    }
}

/// pixiv 小说：搜索列表项与详情共用一套字段，`content` 只有详情接口才带正文。
public struct Novel: Codable, Hashable, Sendable, Identifiable {
    public var id: Int64
    public var title: String
    public var userName: String
    public var userId: Int64
    public var description: String
    public var tags: [String]
    /// 标签原名 -> 官方译文（详情接口 `tags[].translation`，没有就空）。
    public var tagTranslations: [String: String]
    /// 搜索接口给的字数（详情接口换成 `characterCount`）。
    public var textCount: Int
    public var bookmarkCount: Int
    public var coverUrl: String
    public var createDate: String
    public var isOriginal: Bool
    /// 年龄分级：0 全年龄、1 R-18、2 R-18G（`xRestrict` / `x_restrict`）。
    public var xRestrict: Int
    public var seriesId: Int64?
    public var seriesTitle: String?
    public var seriesOrder: Int?
    public var content: String
    public var characterCount: Int
    public var readingTime: Int
    public var viewCount: Int
    /// 正文内嵌插画：imageId（`[uploadedimage:ID]` 的 ID，或 `[pixivimage:ID]` 的插画 ID）→ 图片。
    public var embeddedImages: [String: NovelEmbeddedImage]

    public init(
        id: Int64,
        title: String,
        userName: String,
        userId: Int64,
        description: String,
        tags: [String],
        tagTranslations: [String: String] = [:],
        textCount: Int,
        bookmarkCount: Int,
        coverUrl: String,
        createDate: String,
        isOriginal: Bool = false,
        xRestrict: Int = 0,
        seriesId: Int64? = nil,
        seriesTitle: String? = nil,
        seriesOrder: Int? = nil,
        content: String = "",
        characterCount: Int = 0,
        readingTime: Int = 0,
        viewCount: Int = 0,
        embeddedImages: [String: NovelEmbeddedImage] = [:]
    ) {
        self.id = id
        self.title = title
        self.userName = userName
        self.userId = userId
        self.description = description
        self.tags = tags
        self.tagTranslations = tagTranslations
        self.textCount = textCount
        self.bookmarkCount = bookmarkCount
        self.coverUrl = coverUrl
        self.createDate = createDate
        self.isOriginal = isOriginal
        self.xRestrict = xRestrict
        self.seriesId = seriesId
        self.seriesTitle = seriesTitle
        self.seriesOrder = seriesOrder
        self.content = content
        self.characterCount = characterCount
        self.readingTime = readingTime
        self.viewCount = viewCount
        self.embeddedImages = embeddedImages
    }

    enum CodingKeys: String, CodingKey {
        case id, title, userName, userId, description, tags, tagTranslations, textCount, bookmarkCount
        case coverUrl, createDate, isOriginal, xRestrict, seriesId, seriesTitle, seriesOrder
        case content, characterCount, readingTime, viewCount, embeddedImages
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int64.self, forKey: .id) ?? 0
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        userName = try c.decodeIfPresent(String.self, forKey: .userName) ?? ""
        userId = try c.decodeIfPresent(Int64.self, forKey: .userId) ?? 0
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        tagTranslations = try c.decodeIfPresent([String: String].self, forKey: .tagTranslations) ?? [:]
        textCount = try c.decodeIfPresent(Int.self, forKey: .textCount) ?? 0
        bookmarkCount = try c.decodeIfPresent(Int.self, forKey: .bookmarkCount) ?? 0
        coverUrl = try c.decodeIfPresent(String.self, forKey: .coverUrl) ?? ""
        createDate = try c.decodeIfPresent(String.self, forKey: .createDate) ?? ""
        isOriginal = try c.decodeIfPresent(Bool.self, forKey: .isOriginal) ?? false
        xRestrict = try c.decodeIfPresent(Int.self, forKey: .xRestrict) ?? 0
        seriesId = try c.decodeIfPresent(Int64.self, forKey: .seriesId)
        seriesTitle = try c.decodeIfPresent(String.self, forKey: .seriesTitle)
        seriesOrder = try c.decodeIfPresent(Int.self, forKey: .seriesOrder)
        content = try c.decodeIfPresent(String.self, forKey: .content) ?? ""
        characterCount = try c.decodeIfPresent(Int.self, forKey: .characterCount) ?? 0
        readingTime = try c.decodeIfPresent(Int.self, forKey: .readingTime) ?? 0
        viewCount = try c.decodeIfPresent(Int.self, forKey: .viewCount) ?? 0
        embeddedImages = try c.decodeIfPresent([String: NovelEmbeddedImage].self, forKey: .embeddedImages) ?? [:]
    }

    /// 字数文案（`5613 字`），没有数据时为空串。
    public var charLabel: String {
        let count = characterCount > 0 ? characterCount : textCount
        return count > 0 ? L10n.commonChars(count) : ""
    }

    /// 阅读时长（分钟），不足一分钟返回 0。
    public var readMinutes: Int { readingTime / 60 }
}

/// 搜索到的画师 / 推荐用户。
public struct PixivUser: Codable, Hashable, Sendable, Identifiable {
    public var userId: Int64
    public var name: String
    public var avatarUrl: String
    public var account: String
    /// 最多 3 张作品预览（插画优先，没有插画时退回小说封面）。
    public var previews: [UserPreviewThumb]
    /// 接口直接给的关注态；nil 表示未知，需要 FollowButton 自己查。
    public var isFollowed: Bool?

    public var id: Int64 { userId }
    public var profileUrl: String { "https://www.pixiv.net/users/\(userId)" }

    public init(
        userId: Int64,
        name: String,
        avatarUrl: String = "",
        account: String = "",
        previews: [UserPreviewThumb] = [],
        isFollowed: Bool? = nil
    ) {
        self.userId = userId
        self.name = name
        self.avatarUrl = avatarUrl
        self.account = account
        self.previews = previews
        self.isFollowed = isFollowed
    }

    enum CodingKeys: String, CodingKey {
        case userId, name, avatarUrl, account, previews, isFollowed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = try c.decodeIfPresent(Int64.self, forKey: .userId) ?? 0
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl) ?? ""
        account = try c.decodeIfPresent(String.self, forKey: .account) ?? ""
        previews = try c.decodeIfPresent([UserPreviewThumb].self, forKey: .previews) ?? []
        isFollowed = try c.decodeIfPresent(Bool.self, forKey: .isFollowed)
    }
}

/// 自己的账号资料（App API `/v2/user/detail` 的 user + profile）。
public struct MyProfile: Codable, Hashable, Sendable {
    public var userId: Int64
    public var name: String
    public var avatarUrl: String
    public var comment: String
    public var totalIllusts: Int
    public var followingCount: Int?

    public init(
        userId: Int64,
        name: String,
        avatarUrl: String = "",
        comment: String = "",
        totalIllusts: Int = 0,
        followingCount: Int? = nil
    ) {
        self.userId = userId
        self.name = name
        self.avatarUrl = avatarUrl
        self.comment = comment
        self.totalIllusts = totalIllusts
        self.followingCount = followingCount
    }
}

/// 画师全部投稿索引摘要：`ajax/user/{id}/profile/all`。
public struct UserWorkSummary: Codable, Hashable, Sendable {
    /// 插画 + 漫画总数。
    public var illustCount: Int
    /// 小说 id，按 id 倒序。
    public var novelIds: [Int64]

    public init(illustCount: Int, novelIds: [Int64]) {
        self.illustCount = illustCount
        self.novelIds = novelIds
    }
}

/// 画师主页用的资料（网页 `ajax/user/{id}?full=1`）。
public struct UserProfile: Codable, Hashable, Sendable {
    public var userId: Int64
    public var name: String
    public var avatarUrl: String
    public var comment: String
    public var isFollowed: Bool
    public var following: Int
    public var illustCount: Int

    public init(
        userId: Int64,
        name: String,
        avatarUrl: String,
        comment: String,
        isFollowed: Bool,
        following: Int,
        illustCount: Int = 0
    ) {
        self.userId = userId
        self.name = name
        self.avatarUrl = avatarUrl
        self.comment = comment
        self.isFollowed = isFollowed
        self.following = following
        self.illustCount = illustCount
    }
}
