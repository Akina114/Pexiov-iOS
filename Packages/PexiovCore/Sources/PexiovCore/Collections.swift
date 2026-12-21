import Foundation

/// 珍藏册（pixiv 网页的 collections，一册里可以混放插画、漫画、小说）。
public struct CollectionItem: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var userId: Int64
    public var userName: String
    public var userAvatar: String
    public var coverUrl: String
    public var tags: [String]
    public var viewCount: Int
    public var xRestrict: Int
    public var publishedAt: String

    /// 网页版地址，详情只能在浏览器里看。
    public var webUrl: String { "https://www.pixiv.net/collections/\(id)" }

    public init(
        id: String,
        title: String,
        userId: Int64 = 0,
        userName: String = "",
        userAvatar: String = "",
        coverUrl: String = "",
        tags: [String] = [],
        viewCount: Int = 0,
        xRestrict: Int = 0,
        publishedAt: String = ""
    ) {
        self.id = id
        self.title = title
        self.userId = userId
        self.userName = userName
        self.userAvatar = userAvatar
        self.coverUrl = coverUrl
        self.tags = tags
        self.viewCount = viewCount
        self.xRestrict = xRestrict
        self.publishedAt = publishedAt
    }
}

/// 珍藏册里的一件作品（插画或小说）。
public struct CollectionWork: Codable, Hashable, Sendable, Identifiable {
    public var id: Int64
    public var kind: String
    public var title: String
    public var userName: String
    public var imageUrl: String

    public init(id: Int64, kind: String, title: String, userName: String, imageUrl: String) {
        self.id = id
        self.kind = kind
        self.title = title
        self.userName = userName
        self.imageUrl = imageUrl
    }
}

/// 珍藏册接口解析（对应原版 `data/CollectionApi.kt`）。
public enum CollectionParsers {
    private static let tileRegex = try! NSRegularExpression(
        pattern: "data-ga4-entity-id=\"(illust|novel)/(\\d+)\".*?<img src=\"([^\"]+)\" alt=\"([^\"]*)\"",
        options: [.dotMatchesLineSeparators]
    )

    /// `?limit=40&offset=...&tags[0]=...`；服务端只认数组参数 `tags[0]`。
    public static func searchURL(tags: [String], offset: Int) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.pixiv.net"
        components.path = "/ajax/collections/search"
        var parts = ["limit=40", "offset=\(max(offset, 0))"]
        let cleaned = tags.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        for (index, tag) in cleaned.enumerated() {
            let encoded = tag.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            parts.append("tags%5B\(index)%5D=\(encoded)")
        }
        components.percentEncodedQuery = parts.joined(separator: "&")
        return components.url
    }

    public static func parseSearch(_ body: String) -> [CollectionItem] {
        guard let root = PixivParsers.parseObject(body),
              let bodyObj = root["body"] as? [String: Any],
              let thumbnails = bodyObj["thumbnails"] as? [String: Any],
              let array = thumbnails["collection"] as? [Any] else { return [] }
        return array.compactMap { element in
            guard let obj = element as? [String: Any], let id = nonBlankString(obj["id"]) else { return nil }
            let rawCover = nonBlankString(obj["thumbnailImageUrl"]) ?? ""
            let cover = rawCover.contains("/thumbnail") ? rawCover + "?format=png" : rawCover
            let tags: [String] = (obj["tags"] as? [Any])?.compactMap { item in
                guard !(item is NSNull) else { return nil }
                if let text = item as? String { return text }
                if let number = item as? NSNumber { return number.stringValue }
                return nil
            } ?? []
            return CollectionItem(
                id: id,
                title: nonBlankString(obj["title"]) ?? "",
                userId: int64Value(obj["userId"]) ?? 0,
                userName: nonBlankString(obj["userName"]) ?? "",
                userAvatar: nonBlankString(obj["profileImageUrl"]) ?? "",
                coverUrl: cover,
                tags: tags,
                viewCount: intValue(obj["viewCount"]) ?? 0,
                xRestrict: intValue(obj["xRestrict"]) ?? 0,
                publishedAt: nonBlankString(obj["publishedDateTime"]) ?? ""
            )
        }
    }

    public static func parseRecommendedTags(_ body: String) -> [String] {
        guard let root = PixivParsers.parseObject(body),
              let bodyObj = root["body"] as? [String: Any],
              let tags = bodyObj["recommendedTags"] as? [Any] else { return [] }
        return tags.compactMap { item in
            guard !(item is NSNull) else { return nil }
            if let text = item as? String { return text }
            if let number = item as? NSNumber { return number.stringValue }
            return nil
        }
    }

    public static func parseDetail(_ html: String) -> [CollectionWork] {
        let ns = html as NSString
        var result: [CollectionWork] = []
        var seen = Set<Int64>()
        for match in tileRegex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            guard match.numberOfRanges > 4 else { continue }
            let kind = ns.substring(with: match.range(at: 1))
            guard let workId = Int64(ns.substring(with: match.range(at: 2))), workId > 0 else { continue }
            let image = ns.substring(with: match.range(at: 3))
            let alt = ns.substring(with: match.range(at: 4))
            let title: String
            if let range = alt.range(of: " - ") {
                title = String(alt[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                title = alt.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            var userName = ""
            if let dash = alt.range(of: " - ") {
                let rest = alt[dash.upperBound...]
                if let no = rest.range(of: "の") {
                    userName = String(rest[..<no.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                } else {
                    userName = rest.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            if seen.insert(workId).inserted {
                result.append(CollectionWork(id: workId, kind: kind, title: title, userName: userName, imageUrl: image))
            }
        }
        return result
    }

    private static func nonBlankString(_ value: Any?) -> String? {
        guard let value, !(value is NSNull) else { return nil }
        let text: String
        if let string = value as? String {
            text = string
        } else if let number = value as? NSNumber {
            text = number.stringValue
        } else {
            return nil
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func intValue(_ value: Any?) -> Int? {
        guard let value, !(value is NSNull) else { return nil }
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String { return Int(text) }
        return nil
    }

    private static func int64Value(_ value: Any?) -> Int64? {
        guard let value, !(value is NSNull) else { return nil }
        if let number = value as? NSNumber { return number.int64Value }
        if let text = value as? String { return Int64(text) }
        return nil
    }
}
