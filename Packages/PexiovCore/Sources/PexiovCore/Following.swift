import CoreFoundation
import Foundation

public enum FollowVisibility: String, Codable, CaseIterable, Hashable, Sendable {
    case `public` = "public"
    case `private` = "private"

    public var label: String {
        switch self {
        case .public: return L10n.commonPublic
        case .private: return L10n.followPrivate
        }
    }
}

public struct FollowedAuthor: Hashable, Sendable {
    public var user: PixivUser
    public var account: String
    public var works: [Illust]

    public init(user: PixivUser, account: String = "", works: [Illust] = []) {
        self.user = user
        self.account = account
        self.works = works
    }
}

public struct FollowingPage: Hashable, Sendable {
    public var authors: [FollowedAuthor]
    public var nextOffset: Int?

    public init(authors: [FollowedAuthor], nextOffset: Int?) {
        self.authors = authors
        self.nextOffset = nextOffset
    }

    public func append(_ page: FollowingPage) -> FollowingPage {
        var seen = Set<Int64>()
        var merged: [FollowedAuthor] = []
        for author in authors + page.authors where seen.insert(author.user.userId).inserted {
            merged.append(author)
        }
        return FollowingPage(authors: merged, nextOffset: page.nextOffset)
    }
}

public enum FollowingError: Error, Equatable, Sendable, LocalizedError {
    case invalidResponse(String)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse(let reason): return reason
        }
    }
}

/// 关注的作者列表解析（对应原版 `data/FollowingPage.kt`）。
public enum FollowingParsers {
    public static func url(owner: Int64, visibility: FollowVisibility, offset: Int) -> String? {
        guard owner > 0, offset >= 0 else { return nil }
        return "https://app-api.pixiv.net/v1/user/following?user_id=\(owner)&restrict=\(visibility.rawValue)&filter=for_android&offset=\(offset)"
    }

    public static func parse(
        _ body: String,
        owner: Int64,
        visibility: FollowVisibility,
        offset: Int
    ) throws -> FollowingPage {
        guard let root = PixivParsers.parseObject(body) else {
            throw FollowingError.invalidResponse(L10n.followInvalidFollowingListResponseFormat)
        }
        guard let entries = root["user_previews"] as? [Any] else {
            throw FollowingError.invalidResponse(L10n.followFollowingListMissing)
        }
        var authors: [FollowedAuthor] = []
        var seen = Set<Int64>()
        for value in entries {
            guard let preview = value as? [String: Any],
                  let user = preview["user"] as? [String: Any],
                  let idText = text(user["id"]), let userId = Int64(idText), userId > 0 else { continue }
            var avatar = ""
            if let images = user["profile_image_urls"] as? [String: Any] {
                let medium = text(images["medium"]) ?? ""
                avatar = medium.isEmpty ? (text(images["px_170x170"]) ?? "") : medium
            }
            let rawName = text(user["name"]) ?? ""
            let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "UID \(userId)" : rawName
            let profile = PixivUser(userId: userId, name: name, avatarUrl: avatar)
            let works: [Illust]
            if (text(preview["is_muted"]) ?? "").lowercased() == "true" {
                works = []
            } else {
                var seenWorks = Set<Int64>()
                works = ((preview["illusts"] as? [Any]) ?? []).compactMap { entry -> Illust? in
                    guard let obj = entry as? [String: Any], let work = parseWork(obj, user: profile) else { return nil }
                    return seenWorks.insert(work.id).inserted ? work : nil
                }
            }
            let account = text(user["account"]) ?? ""
            guard seen.insert(userId).inserted else { continue }
            authors.append(FollowedAuthor(user: profile, account: account, works: works))
        }
        if !entries.isEmpty, authors.isEmpty {
            throw FollowingError.invalidResponse(L10n.followInvalidFollowingListData)
        }
        let next = nextOffset(text(root["next_url"]), owner: owner, visibility: visibility, offset: offset, hasAuthors: !authors.isEmpty)
        return FollowingPage(authors: authors, nextOffset: next)
    }

    private static func nextOffset(
        _ raw: String?,
        owner: Int64,
        visibility: FollowVisibility,
        offset: Int,
        hasAuthors: Bool
    ) -> Int? {
        guard hasAuthors, let raw, !raw.isEmpty,
              let components = URLComponents(string: raw),
              components.scheme == "https",
              components.host == "app-api.pixiv.net",
              components.port == nil || components.port == 443,
              components.path == "/v1/user/following",
              components.fragment == nil else { return nil }
        let items = components.queryItems ?? []
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
        if let uid = value("user_id"), Int64(uid) != owner { return nil }
        if let mode = value("restrict"), mode != visibility.rawValue { return nil }
        guard let offsetText = value("offset"), let next = Int(offsetText), next > offset else { return nil }
        return next
    }

    private static func parseWork(_ obj: [String: Any], user: PixivUser) -> Illust? {
        let visible = (text(obj["visible"]) ?? "").lowercased()
        if visible == "false" { return nil }
        if (text(obj["is_muted"]) ?? "").lowercased() == "true" { return nil }
        var work = PixivParsers.parseAppIllust(obj, rank: 0)
        guard work.id > 0, work.userId == 0 || work.userId == user.userId else { return nil }
        if work.thumbUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let images = obj["image_urls"] as? [String: Any] {
                work.thumbUrl = text(images["square_medium"]) ?? ""
            }
        }
        if work.thumbUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        work.userId = user.userId
        work.userName = user.name
        return work
    }

    private static func text(_ value: Any?) -> String? {
        guard let value, !(value is NSNull) else { return nil }
        if let string = value as? String { return string }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "true" : "false" }
            return number.stringValue
        }
        return nil
    }
}
