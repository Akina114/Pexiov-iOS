import CoreFoundation
import Foundation

public struct FeedEntry: Hashable, Sendable {
    public var work: Illust
    public var avatarUrl: String

    public init(work: Illust, avatarUrl: String = "") {
        self.work = work
        self.avatarUrl = avatarUrl
    }
}

public struct FeedPage: Hashable, Sendable {
    public var entries: [FeedEntry]
    public var nextOffset: Int?

    public init(entries: [FeedEntry], nextOffset: Int?) {
        self.entries = entries
        self.nextOffset = nextOffset
    }

    public func append(_ page: FeedPage) -> FeedPage {
        var seen = Set<Int64>()
        var merged: [FeedEntry] = []
        for entry in entries + page.entries where seen.insert(entry.work.id).inserted {
            merged.append(entry)
        }
        return FeedPage(entries: merged, nextOffset: page.nextOffset)
    }
}

public enum FollowFeedError: Error, Equatable, Sendable, LocalizedError {
    case invalidResponse(String)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse(let reason): return reason
        }
    }
}

/// 关注动态 / 新作提醒共用接口解析（对应原版 `data/FollowFeed.kt`）。
public enum FollowFeedParsers {
    public static let endpoint = "https://app-api.pixiv.net/v2/illust/follow"

    public static func url(offset: Int) -> String? {
        guard offset >= 0 else { return nil }
        return endpoint + "?restrict=all" + (offset > 0 ? "&offset=\(offset)" : "")
    }

    public static func parse(_ body: String, offset: Int = 0) throws -> FeedPage {
        guard let root = PixivParsers.parseObject(body) else {
            throw FollowFeedError.invalidResponse(L10n.followInvalidFeedResponseFormat)
        }
        guard let items = root["illusts"] as? [Any] else {
            throw FollowFeedError.invalidResponse(L10n.followFeedWorksListMissing)
        }
        var hidden = false
        var entries: [FeedEntry] = []
        var seen = Set<Int64>()
        for value in items {
            guard let obj = value as? [String: Any] else { continue }
            if isHidden(obj) || (obj["user"] as? [String: Any]).map(isHidden) == true {
                hidden = true
                continue
            }
            guard let entry = parseEntry(obj), seen.insert(entry.work.id).inserted else { continue }
            entries.append(entry)
        }
        if !items.isEmpty, !hidden, entries.isEmpty {
            throw FollowFeedError.invalidResponse(L10n.followInvalidFeedData)
        }
        let next: Int?
        if items.isEmpty {
            next = nil
        } else {
            next = nextOffset(text(root["next_url"]), offset: offset)
        }
        return FeedPage(entries: entries, nextOffset: next)
    }

    private static func parseEntry(_ obj: [String: Any]) -> FeedEntry? {
        guard let user = obj["user"] as? [String: Any] else { return nil }
        guard let images = obj["image_urls"] as? [String: Any],
              let thumb = ["medium", "large", "square_medium"].lazy.compactMap({ validImage(text(images[$0])) }).first else {
            return nil
        }
        var work = PixivParsers.parseAppIllust(obj, rank: 0)
        guard work.id > 0, work.userId > 0 else { return nil }
        if work.userName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            work.userName = "UID \(work.userId)"
        }
        work.thumbUrl = thumb
        var avatar = ""
        if let profile = user["profile_image_urls"] as? [String: Any] {
            avatar = ["medium", "px_170x170"].lazy.compactMap({ validImage(text(profile[$0])) }).first ?? ""
        }
        return FeedEntry(work: work, avatarUrl: avatar)
    }

    /// 限定原始站点、路径、查询项和单调递增的十进制偏移。
    private static func nextOffset(_ raw: String, offset: Int) -> Int? {
        guard raw.hasPrefix(endpoint + "?"), !raw.contains("%") else { return nil }
        guard let url = URL(string: raw),
              url.absoluteString == raw,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.fragment == nil else { return nil }
        let items = components.queryItems ?? []
        let names = items.map(\.name)
        guard items.count == Set(names).count else { return nil }
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
        guard value("restrict") == "all" else { return nil }
        let filter = value("filter")
        if let filter, filter != "for_android", filter != "for_ios" { return nil }
        guard items.count == (filter == nil ? 2 : 3) else { return nil }
        guard let digits = value("offset"), !digits.isEmpty,
              digits.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }),
              let parsed = Int(digits), parsed > offset else { return nil }
        return parsed
    }

    private static func validImage(_ raw: String) -> String? {
        guard let components = URLComponents(string: raw),
              components.scheme == "https",
              components.host == "i.pximg.net" || components.host == "s.pximg.net",
              components.port == nil || components.port == 443,
              components.user == nil,
              components.password == nil,
              let url = components.url else { return nil }
        return url.absoluteString
    }

    private static func text(_ value: Any?) -> String {
        guard let value, !(value is NSNull) else { return "" }
        if let string = value as? String { return string }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "true" : "false" }
            return number.stringValue
        }
        return ""
    }

    private static func isHidden(_ obj: [String: Any]) -> Bool {
        let visible = text(obj["visible"]).lowercased()
        if visible == "false" || visible == "0" { return true }
        let muted = text(obj["is_muted"]).lowercased()
        if muted == "true" || muted == "1" { return true }
        return false
    }
}
