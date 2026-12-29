import Foundation

/// FANBOX 创作者（`creator.get` / 推荐列表 / 搜索结果）。
public struct FanboxCreator: Codable, Hashable, Sendable, Identifiable {
    public var creatorId: String
    public var name: String
    public var iconUrl: String
    public var description: String
    public var coverImageUrl: String
    public var category: String
    public var hasAdultContent: Bool
    public var isStopped: Bool
    public var profileLinks: [String]

    public var id: String { creatorId }

    public init(
        creatorId: String,
        name: String,
        iconUrl: String = "",
        description: String = "",
        coverImageUrl: String = "",
        category: String = "",
        hasAdultContent: Bool = false,
        isStopped: Bool = false,
        profileLinks: [String] = []
    ) {
        self.creatorId = creatorId
        self.name = name
        self.iconUrl = iconUrl
        self.description = description
        self.coverImageUrl = coverImageUrl
        self.category = category
        self.hasAdultContent = hasAdultContent
        self.isStopped = isStopped
        self.profileLinks = profileLinks
    }
}

public struct FanboxCreatorPage: Codable, Hashable, Sendable {
    public var items: [FanboxCreator]
    public var count: Int
    public var nextPage: Int?

    public init(items: [FanboxCreator], count: Int? = nil, nextPage: Int? = nil) {
        self.items = items
        self.count = count ?? items.count
        self.nextPage = nextPage
    }
}

/// FANBOX 投稿列表项。
public struct FanboxPost: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var creatorId: String
    public var title: String
    public var coverImageUrl: String
    public var excerpt: String
    public var publishedAt: String
    public var feeRequired: Int
    public var isRestricted: Bool
    public var tags: [String]
    public var isPinned: Bool
    public var likeCount: Int
    public var commentCount: Int
    public var type: String
    public var authorName: String
    public var authorIconUrl: String

    /// 展示层使用的标题（空标题时按当前界面语言兜底）。
    public var displayTitle: String {
        title.isEmpty ? L10n.fanboxUntitled : title
    }

    public init(
        id: String,
        creatorId: String,
        title: String,
        coverImageUrl: String = "",
        excerpt: String = "",
        publishedAt: String = "",
        feeRequired: Int = 0,
        isRestricted: Bool = false,
        tags: [String] = [],
        isPinned: Bool = false,
        likeCount: Int = 0,
        commentCount: Int = 0,
        type: String = "",
        authorName: String = "",
        authorIconUrl: String = ""
    ) {
        self.id = id
        self.creatorId = creatorId
        self.title = title
        self.coverImageUrl = coverImageUrl
        self.excerpt = excerpt
        self.publishedAt = publishedAt
        self.feeRequired = feeRequired
        self.isRestricted = isRestricted
        self.tags = tags
        self.isPinned = isPinned
        self.likeCount = likeCount
        self.commentCount = commentCount
        self.type = type
        self.authorName = authorName
        self.authorIconUrl = authorIconUrl
    }
}

public struct FanboxPostRef: Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var publishedAt: String

    /// 展示层使用的标题（空标题时按当前界面语言兜底）。
    public var displayTitle: String {
        title.isEmpty ? L10n.fanboxUntitled : title
    }

    public init(id: String, title: String = "", publishedAt: String = "") {
        self.id = id
        self.title = title
        self.publishedAt = publishedAt
    }
}

public struct FanboxPostPage: Codable, Hashable, Sendable {
    public var items: [FanboxPost]
    public var nextUrl: String?
    public var count: Int

    public init(items: [FanboxPost], nextUrl: String? = nil, count: Int? = nil) {
        self.items = items
        self.nextUrl = nextUrl
        self.count = count ?? items.count
    }
}

public struct FanboxBlock: Codable, Hashable, Sendable {
    public var type: String
    public var text: String
    public var imageId: String
    public var fileId: String
    public var url: String
    public var urlEmbedId: String

    public init(
        type: String,
        text: String = "",
        imageId: String = "",
        fileId: String = "",
        url: String = "",
        urlEmbedId: String = ""
    ) {
        self.type = type
        self.text = text
        self.imageId = imageId
        self.fileId = fileId
        self.url = url
        self.urlEmbedId = urlEmbedId
    }
}

public struct FanboxPostImage: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var url: String
    public var width: Int
    public var height: Int

    public init(id: String, url: String, width: Int = 0, height: Int = 0) {
        self.id = id
        self.url = url
        self.width = width
        self.height = height
    }
}

public struct FanboxFile: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var size: Int64
    public var url: String

    public init(id: String, name: String, size: Int64 = 0, url: String) {
        self.id = id
        self.name = name
        self.size = size
        self.url = url
    }
}

public struct FanboxEmbed: Codable, Hashable, Sendable {
    public var type: String
    public var postId: String
    public var postTitle: String
    public var url: String

    public init(type: String, postId: String = "", postTitle: String = "", url: String = "") {
        self.type = type
        self.postId = postId
        self.postTitle = postTitle
        self.url = url
    }
}

public struct FanboxPostDetail: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var creatorId: String
    public var title: String
    public var coverImageUrl: String
    public var publishedAt: String
    public var updatedAt: String
    public var feeRequired: Int
    public var isRestricted: Bool
    public var type: String
    public var tags: [String]
    public var excerpt: String
    public var blocks: [FanboxBlock]
    public var images: [String: FanboxPostImage]
    public var files: [String: FanboxFile]
    public var embeds: [String: FanboxEmbed]
    public var isPinned: Bool
    public var likeCount: Int
    public var commentCount: Int
    public var prevPost: FanboxPostRef?
    public var nextPost: FanboxPostRef?
    public var authorName: String
    public var authorIconUrl: String

    public init(
        id: String,
        creatorId: String,
        title: String,
        coverImageUrl: String = "",
        publishedAt: String = "",
        updatedAt: String = "",
        feeRequired: Int = 0,
        isRestricted: Bool = false,
        type: String = "",
        tags: [String] = [],
        excerpt: String = "",
        blocks: [FanboxBlock] = [],
        images: [String: FanboxPostImage] = [:],
        files: [String: FanboxFile] = [:],
        embeds: [String: FanboxEmbed] = [:],
        isPinned: Bool = false,
        likeCount: Int = 0,
        commentCount: Int = 0,
        prevPost: FanboxPostRef? = nil,
        nextPost: FanboxPostRef? = nil,
        authorName: String = "",
        authorIconUrl: String = ""
    ) {
        self.id = id
        self.creatorId = creatorId
        self.title = title
        self.coverImageUrl = coverImageUrl
        self.publishedAt = publishedAt
        self.updatedAt = updatedAt
        self.feeRequired = feeRequired
        self.isRestricted = isRestricted
        self.type = type
        self.tags = tags
        self.excerpt = excerpt
        self.blocks = blocks
        self.images = images
        self.files = files
        self.embeds = embeds
        self.isPinned = isPinned
        self.likeCount = likeCount
        self.commentCount = commentCount
        self.prevPost = prevPost
        self.nextPost = nextPost
        self.authorName = authorName
        self.authorIconUrl = authorIconUrl
    }

    /// 展示层使用的标题（空标题时按当前界面语言兜底）。
    public var displayTitle: String {
        title.isEmpty ? L10n.fanboxUntitled : title
    }
}

public struct FanboxPlan: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var fee: Int
    public var description: String
    public var coverImageUrl: String

    public var displayTitle: String {
        title.isEmpty ? L10n.fanboxPlan(id) : title
    }

    public init(id: String, title: String, fee: Int = 0, description: String = "", coverImageUrl: String = "") {
        self.id = id
        self.title = title
        self.fee = fee
        self.description = description
        self.coverImageUrl = coverImageUrl
    }
}

public struct FanboxTag: Codable, Hashable, Sendable, Identifiable {
    public var tag: String
    public var count: Int
    public var coverImageUrl: String

    public var id: String { tag }

    public init(tag: String, count: Int = 0, coverImageUrl: String = "") {
        self.tag = tag
        self.count = count
        self.coverImageUrl = coverImageUrl
    }
}

public struct FanboxTagCount: Codable, Hashable, Sendable, Identifiable {
    public var value: String
    public var count: Int

    public var id: String { value }

    public init(value: String, count: Int = 0) {
        self.value = value
        self.count = count
    }
}

/// FANBOX 接口地址（纯函数）。
public enum FanboxUrls {
    public static let apiBase = "https://api.fanbox.cc"
    public static let webBase = "https://www.fanbox.cc"

    private static func enc(_ s: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    public static func creator(_ creatorId: String) -> String {
        "\(apiBase)/creator.get?creatorId=\(enc(creatorId))"
    }

    public static func recommendedCreators(limit: Int = 12) -> String {
        "\(apiBase)/creator.listRecommended?limit=\(limit)"
    }

    public static func officialPosts(limit: Int = 5) -> String {
        "\(apiBase)/post.getOfficial?limit=\(limit)"
    }

    public static func searchCreators(query: String, page: Int = 1) -> String {
        "\(apiBase)/creator.search?q=\(enc(query))&page=\(page)"
    }

    public static func creatorsByIds(_ userIds: [Int64]) -> String {
        "\(apiBase)/creator.listByIds?" + userIds.map { "creatorUserIds%5B%5D=\($0)" }.joined(separator: "&")
    }

    public static func searchTags(query: String) -> String {
        "\(apiBase)/tag.search?q=\(enc(query))"
    }

    public static func featuredTags(creatorId: String) -> String {
        "\(apiBase)/tag.getFeatured?creatorId=\(enc(creatorId))"
    }

    public static func plans(creatorId: String) -> String {
        "\(apiBase)/plan.listCreator?creatorId=\(enc(creatorId))"
    }

    public static func creatorPostPages(creatorId: String, sort: String = "newest") -> String {
        "\(apiBase)/post.paginateCreator?creatorId=\(enc(creatorId))&sort=\(enc(sort))"
    }

    public static func creatorPosts(
        creatorId: String,
        limit: Int = 10,
        sort: String? = nil,
        withPinned: Bool = false
    ) -> String {
        let tail = sort.flatMap { $0.isEmpty ? nil : "&sort=\(enc($0))" } ?? ""
        let pinned = withPinned ? "&withPinned=true" : ""
        return "\(apiBase)/post.listCreator?creatorId=\(enc(creatorId))&limit=\(limit)\(tail)\(pinned)"
    }

    public static func taggedPosts(tag: String, limit: Int = 20) -> String {
        "\(apiBase)/post.listTagged?tag=\(enc(tag))&limit=\(limit)"
    }

    private static func isSafeNext(_ raw: String?, path: String) -> Bool {
        guard let raw, let components = URLComponents(string: raw) else { return false }
        return components.scheme?.lowercased() == "https"
            && components.host?.lowercased() == "api.fanbox.cc"
            && components.user == nil
            && components.password == nil
            && components.port == nil
            && components.path == path
            && components.fragment == nil
    }

    public static func nextTagged(_ current: String?) -> String? {
        guard let current, isSafeNext(current, path: "/post.listTagged") else { return nil }
        return current
    }

    public static func nextCreatorPage(_ current: String?) -> String? {
        guard let current, isSafeNext(current, path: "/post.listCreator") else { return nil }
        return current
    }

    public static func post(_ postId: String) -> String {
        "\(apiBase)/post.info?postId=\(enc(postId))"
    }

    public static func postWebUrl(_ postId: String) -> String {
        "\(webBase)/posts/\(enc(postId))"
    }

    public static func creatorWebUrl(_ creatorId: String) -> String {
        "\(webBase)/@\(enc(creatorId))"
    }

    public static func tagWebUrl(_ tag: String) -> String {
        "\(webBase)/tags/\(enc(tag))"
    }

    public static func plansWebUrl(_ creatorId: String) -> String {
        "\(webBase)/@\(enc(creatorId))/plans"
    }

    public static func planWebUrl(creatorId: String, planId: String) -> String {
        "\(webBase)/@\(enc(creatorId))/plans/\(enc(planId))"
    }
}

/// FANBOX 链接识别：`fanbox.cc/@creator`、`/@creator/posts/123`、`/posts/123`、`/tags/xx`、旧子域。
public enum FanboxLink: Hashable, Sendable {
    case creator(String)
    case post(creatorId: String, postId: String)
    case tag(String)
    case search(String)

    private static let nonCreatorSubdomains: Set<String> = [
        "www", "api", "downloads", "uploads", "static", "assets", "pixiv",
    ]

    private static func digits(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        let asciiDigits = value.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 48 && scalar.value <= 57
        }
        return asciiDigits ? value : nil
    }

    /// 从任意文本 / URL 里认出 FANBOX 链接；不是 FANBOX 返回 nil。
    public static func parse(_ raw: String?) -> FanboxLink? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == "https" else { return nil }
        let host = components.host?.lowercased() ?? ""
        let segments = components.path.split(separator: "/").map(String.init)
        if host.hasSuffix(".fanbox.cc") {
            let sub = String(host.dropLast(".fanbox.cc".count))
            if !sub.isEmpty, !sub.contains("."), !nonCreatorSubdomains.contains(sub) {
                if segments.first == "plans" || segments.first == "plan" {
                    return nil
                }
                if segments.first == "posts", let post = digits(segments.dropFirst().first) {
                    return .post(creatorId: sub, postId: post)
                }
                return .creator(sub)
            }
        }
        guard host == "fanbox.cc" || host == "www.fanbox.cc" else { return nil }
        let first = segments.first ?? ""
        if first == "posts" {
            guard let postId = digits(segments.dropFirst().first) else { return nil }
            return .post(creatorId: "", postId: postId)
        }
        if first == "tags" {
            let tag = segments.dropFirst().first?.removingPercentEncoding ?? ""
            return tag.isEmpty ? nil : .tag(tag)
        }
        if first == "search" {
            let query = components.queryItems?.first(where: { $0.name == "q" })?.value ?? ""
            return query.isEmpty ? nil : .search(query)
        }
        guard first.hasPrefix("@") else { return nil }
        let creatorId = String(first.dropFirst())
        guard !creatorId.isEmpty else { return nil }
        if segments.count > 1, segments[1] == "posts" {
            guard let postId = digits(segments.dropFirst(2).first) else { return nil }
            return .post(creatorId: creatorId, postId: postId)
        }
        if segments.count > 1, segments[1] == "plans" || segments[1] == "plan" {
            return nil
        }
        return .creator(creatorId)
    }
}

/// FANBOX 公开接口的解析（纯函数，可独立测试）。
public enum FanboxParsers {
    private static func object(_ data: Data) -> [String: Any]? {
        guard let raw = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return raw as? [String: Any]
    }

    private static func object(_ data: Data, bodyKey: String) -> [String: Any]? {
        guard let root = object(data) else { return nil }
        return root["body"] as? [String: Any]
    }

    private static func str(_ o: [String: Any], _ key: String) -> String {
        if let value = o[key] as? String { return value }
        if let value = o[key] as? NSNumber { return value.stringValue }
        return ""
    }

    private static func int(_ o: [String: Any], _ key: String) -> Int {
        if let value = o[key] as? NSNumber { return value.intValue }
        if let value = o[key] as? String { return Int(value) ?? 0 }
        return 0
    }

    private static func long(_ o: [String: Any], _ key: String) -> Int64 {
        if let value = o[key] as? NSNumber { return value.int64Value }
        if let value = o[key] as? String { return Int64(value) ?? 0 }
        return 0
    }

    private static func bool(_ o: [String: Any], _ key: String) -> Bool {
        guard let raw = o[key], !(raw is NSNull) else { return false }
        if let number = raw as? NSNumber {
            return CFGetTypeID(number) == CFBooleanGetTypeID() ? number.boolValue : false
        }
        if let value = raw as? Bool { return value }
        return false
    }

    private static func obj(_ o: [String: Any]?, _ key: String) -> [String: Any]? {
        o?[key] as? [String: Any]
    }

    private static func arr(_ o: [String: Any]?, _ key: String) -> [Any]? {
        o?[key] as? [Any]
    }

    private static func stringList(_ o: [String: Any]?, _ key: String) -> [String] {
        (arr(o, key) ?? []).compactMap { element in
            if let s = element as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return s }
            if let row = element as? [String: Any] {
                let s = str(row, "name")
                return s.isEmpty ? nil : s
            }
            return nil
        }
    }

    private static func tagList(_ o: [String: Any]) -> [String] {
        (arr(o, "tags") ?? []).compactMap { element in
            if let s = element as? String { return s.isEmpty ? nil : s }
            if let row = element as? [String: Any] {
                let s = str(row, "name")
                return s.isEmpty ? nil : s
            }
            return nil
        }
    }

    private static func parseCreatorObject(_ o: [String: Any]) -> FanboxCreator? {
        let user = obj(o, "user")
        var creatorId = str(o, "creatorId")
        if creatorId.isEmpty { creatorId = str(user ?? [:], "creatorId") }
        if creatorId.isEmpty { creatorId = str(user ?? [:], "userId") }
        var name = str(user ?? [:], "name")
        if name.isEmpty { name = str(o, "name") }
        guard !creatorId.isEmpty else { return nil }
        let icon = str(user ?? [:], "iconUrl").isEmpty ? str(o, "iconUrl") : str(user ?? [:], "iconUrl")
        return FanboxCreator(
            creatorId: creatorId,
            name: name.isEmpty ? creatorId : name,
            iconUrl: icon,
            description: str(o, "description"),
            coverImageUrl: str(o, "coverImageUrl"),
            category: str(o, "category"),
            hasAdultContent: bool(o, "hasAdultContent"),
            isStopped: bool(o, "isStopped"),
            profileLinks: stringList(o, "profileLinks")
        )
    }

    public static func parseCreator(_ data: Data) -> FanboxCreator? {
        guard let b = object(data, bodyKey: "body") else { return nil }
        return parseCreatorObject(b)
    }

    private static func parseCreatorsObject(_ data: Data) -> FanboxCreatorPage? {
        guard let b = object(data, bodyKey: "body"), let list = arr(b, "creators") else { return nil }
        let items = list.compactMap { element -> FanboxCreator? in
            guard let row = element as? [String: Any] else { return nil }
            return parseCreatorObject(row)
        }
        let count = int(b, "count")
        let next = int(b, "nextPage")
        return FanboxCreatorPage(items: items, count: count > 0 ? count : items.count, nextPage: next > 0 ? next : nil)
    }

    public static func parseCreatorSearch(_ data: Data) -> FanboxCreatorPage? {
        parseCreatorsObject(data)
    }

    public static func parseRecommendedCreators(_ data: Data) -> [FanboxCreator] {
        parseCreatorsObject(data)?.items ?? []
    }

    public static func parseCreatorsByIds(_ data: Data) -> [FanboxCreator] {
        guard let root = object(data), let raw = root["body"] else { return [] }
        if let list = raw as? [Any] {
            return list.compactMap { element -> FanboxCreator? in
                guard let row = element as? [String: Any] else { return nil }
                return parseCreatorObject(row)
            }
        }
        if let b = raw as? [String: Any], let list = arr(b, "creators") {
            return list.compactMap { element -> FanboxCreator? in
                guard let row = element as? [String: Any] else { return nil }
                return parseCreatorObject(row)
            }
        }
        return []
    }

    public static func parseFeaturedTags(_ data: Data) -> [FanboxTag] {
        guard let b = object(data, bodyKey: "body"), let list = arr(b, "featuredTags") else { return [] }
        return list.compactMap { element -> FanboxTag? in
            guard let row = element as? [String: Any] else { return nil }
            let tag = str(row, "tag")
            guard !tag.isEmpty else { return nil }
            return FanboxTag(tag: tag, count: int(row, "count"), coverImageUrl: str(row, "coverImageUrl"))
        }
    }

    public static func parseTagCounts(_ data: Data) -> [FanboxTagCount] {
        guard let root = object(data), let list = root["body"] as? [Any] else { return [] }
        return list.compactMap { element -> FanboxTagCount? in
            guard let row = element as? [String: Any] else { return nil }
            let value = str(row, "value").isEmpty ? str(row, "tag") : str(row, "value")
            guard !value.isEmpty else { return nil }
            return FanboxTagCount(value: value, count: int(row, "count"))
        }
    }

    public static func parsePlans(_ data: Data) -> [FanboxPlan] {
        guard let b = object(data, bodyKey: "body"), let list = arr(b, "plans") else { return [] }
        return list.compactMap { element -> FanboxPlan? in
            guard let row = element as? [String: Any] else { return nil }
            let id = str(row, "id").isEmpty ? str(row, "planId") : str(row, "id")
            guard !id.isEmpty else { return nil }
            let title = str(row, "title")
            return FanboxPlan(
                id: id,
                title: title,
                fee: int(row, "fee"),
                description: str(row, "description"),
                coverImageUrl: str(row, "coverImageUrl")
            )
        }
    }

    public static func parseCreatorPostPages(_ data: Data) -> [String] {
        guard let b = object(data, bodyKey: "body"), let list = arr(b, "pageUrls") else { return [] }
        return list.compactMap { element in
            guard let raw = element as? String else { return nil }
            return FanboxUrls.nextCreatorPage(raw)
        }
    }

    private static func parsePostObject(_ o: [String: Any]) -> FanboxPost? {
        var id = str(o, "id")
        if id.isEmpty { id = str(o, "postId") }
        guard !id.isEmpty else { return nil }
        let user = obj(o, "user")
        let cover = str(obj(o, "cover") ?? [:], "url")
        let title = str(o, "title")
        let published = str(o, "publishedDatetime").isEmpty ? str(o, "publishedAt") : str(o, "publishedDatetime")
        return FanboxPost(
            id: id,
            creatorId: str(o, "creatorId").isEmpty ? str(user ?? [:], "creatorId") : str(o, "creatorId"),
            title: title,
            coverImageUrl: cover.isEmpty ? str(o, "coverImageUrl") : cover,
            excerpt: str(o, "excerpt"),
            publishedAt: published,
            feeRequired: int(o, "feeRequired"),
            isRestricted: bool(o, "isRestricted"),
            tags: tagList(o),
            isPinned: bool(o, "isPinned"),
            likeCount: int(o, "likeCount"),
            commentCount: int(o, "commentCount"),
            type: str(o, "type"),
            authorName: str(user ?? [:], "name"),
            authorIconUrl: str(user ?? [:], "iconUrl")
        )
    }

    public static func parsePostList(_ data: Data) -> FanboxPostPage? {
        guard let root = object(data), let raw = root["body"] else { return nil }
        var items: [Any] = []
        var next: String?
        var count = 0
        if let list = raw as? [Any] {
            items = list
        } else if let b = raw as? [String: Any] {
            guard let list = arr(b, "posts") ?? arr(b, "items") else { return nil }
            items = list
            let nextRaw = str(b, "nextUrl")
            next = nextRaw.isEmpty ? nil : nextRaw
            count = int(b, "count")
        } else {
            return nil
        }
        let parsed = items.compactMap { element -> FanboxPost? in
            guard let row = element as? [String: Any] else { return nil }
            return parsePostObject(row)
        }
        return FanboxPostPage(items: parsed, nextUrl: next, count: count > 0 ? count : parsed.count)
    }

    private static func parsePostRef(_ o: [String: Any]?) -> FanboxPostRef? {
        guard let o else { return nil }
        let id = str(o, "id")
        guard !id.isEmpty else { return nil }
        return FanboxPostRef(
            id: id,
            title: str(o, "title"),
            publishedAt: str(o, "publishedDatetime")
        )
    }

    private static let hrefRegex = try? NSRegularExpression(pattern: #"(?:^|[\s>])href\s*=\s*"([^"]+)""#)
    private static let srcRegex = try? NSRegularExpression(pattern: #"(?:^|[\s>])src\s*=\s*"([^"]+)""#)

    private static func parseEmbed(_ o: [String: Any]) -> FanboxEmbed {
        let type = str(o, "type")
        let postInfo = obj(o, "postInfo")
        let html = str(o, "html")
        var url = ""
        if !html.isEmpty {
            if let match = regexMatch(html, regex: Self.hrefRegex) {
                url = match
            } else if let match = regexMatch(html, regex: Self.srcRegex) {
                url = match
            }
            url = url
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&quot;", with: "\"")
                .replacingOccurrences(of: "&#39;", with: "'")
            if safeHTTPURL(url) == nil { url = "" }
        }
        return FanboxEmbed(
            type: type,
            postId: str(postInfo ?? [:], "id"),
            postTitle: str(postInfo ?? [:], "title"),
            url: url
        )
    }

    private static func regexMatch(_ text: String, regex: NSRegularExpression?) -> String? {
        guard let regex,
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    private static func safeHTTPURL(_ raw: String) -> String? {
        guard let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return nil }
        return raw
    }

    public static func parsePostDetail(_ data: Data) -> FanboxPostDetail? {
        guard let root = object(data), let raw = root["body"] as? [String: Any] else { return nil }
        let o = raw["post"] as? [String: Any] ?? raw
        var id = str(o, "id")
        if id.isEmpty { id = str(o, "postId") }
        guard !id.isEmpty else { return nil }
        let user = obj(o, "user")
        let postBody = obj(o, "body")
        var blocks: [FanboxBlock] = []
        for element in arr(postBody, "blocks") ?? [] {
            guard let row = element as? [String: Any] else { continue }
            blocks.append(FanboxBlock(
                type: str(row, "type"),
                text: str(row, "text"),
                imageId: str(row, "imageId"),
                fileId: str(row, "fileId"),
                url: str(row, "url"),
                urlEmbedId: str(row, "urlEmbedId")
            ))
        }
        var images: [String: FanboxPostImage] = [:]
        if let map = obj(postBody, "imageMap") {
            for (key, value) in map {
                guard let row = value as? [String: Any] else { continue }
                var url = str(row, "originalUrl")
                if url.isEmpty { url = str(row, "thumbnailUrl") }
                if url.isEmpty { url = str(row, "url") }
                guard let safeURL = safeHTTPURL(url) else { continue }
                images[key] = FanboxPostImage(id: key, url: safeURL, width: int(row, "width"), height: int(row, "height"))
            }
        }
        var files: [String: FanboxFile] = [:]
        if let map = obj(postBody, "fileMap") {
            for (key, value) in map {
                guard let row = value as? [String: Any] else { continue }
                guard let url = safeHTTPURL(str(row, "url")) else { continue }
                let name = str(row, "name")
                files[key] = FanboxFile(
                    id: key,
                    name: name.isEmpty ? key : name,
                    size: long(row, "size"),
                    url: url
                )
            }
        }
        var embeds: [String: FanboxEmbed] = [:]
        if let map = obj(postBody, "urlEmbedMap") {
            for (key, value) in map {
                guard let row = value as? [String: Any] else { continue }
                embeds[key] = parseEmbed(row)
            }
        }
        if let map = obj(postBody, "embedMap") {
            for (key, value) in map where embeds[key] == nil {
                guard let row = value as? [String: Any] else { continue }
                embeds[key] = parseEmbed(row)
            }
        }
        let title = str(o, "title")
        let cover = str(o, "coverImageUrl").isEmpty ? str(obj(o, "cover") ?? [:], "url") : str(o, "coverImageUrl")
        return FanboxPostDetail(
            id: id,
            creatorId: str(o, "creatorId").isEmpty ? str(user ?? [:], "creatorId") : str(o, "creatorId"),
            title: title,
            coverImageUrl: cover,
            publishedAt: str(o, "publishedDatetime"),
            updatedAt: str(o, "updatedDatetime"),
            feeRequired: int(o, "feeRequired"),
            isRestricted: bool(o, "isRestricted"),
            type: str(o, "type"),
            tags: tagList(o),
            excerpt: str(o, "excerpt"),
            blocks: blocks,
            images: images,
            files: files,
            embeds: embeds,
            isPinned: bool(o, "isPinned"),
            likeCount: int(o, "likeCount"),
            commentCount: int(o, "commentCount"),
            prevPost: parsePostRef(obj(o, "prevPost")),
            nextPost: parsePostRef(obj(o, "nextPost")),
            authorName: str(user ?? [:], "name"),
            authorIconUrl: str(user ?? [:], "iconUrl")
        )
    }
}
