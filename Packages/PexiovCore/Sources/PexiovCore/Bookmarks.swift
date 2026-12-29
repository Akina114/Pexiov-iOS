import CoreFoundation
import Foundation

/// 账号收藏的可见性（对应原版 `data/BookmarkApi.kt`）。
public enum BookmarkVisibility: String, Codable, CaseIterable, Hashable, Sendable {
    case `public` = "public"
    case `private` = "private"

    public var label: String {
        switch self {
        case .public: return L10n.commonPublic
        case .private: return L10n.bookmarkPrivate
        }
    }
}

/// 一次收藏的可见性与标签集合。
public struct BookmarkSelection: Equatable, Hashable, Sendable {
    public var visibility: BookmarkVisibility
    public var tags: Set<String>

    public init(visibility: BookmarkVisibility, tags: Set<String> = []) {
        self.visibility = visibility
        self.tags = tags
    }

    public var valid: Bool {
        tags.allSatisfy(Self.isValidTag)
    }

    public static func isValidTag(_ tag: String) -> Bool {
        guard !tag.isEmpty else { return false }
        return tag.unicodeScalars.allSatisfy { scalar in
            !scalar.properties.isWhitespace && !CharacterSet.controlCharacters.contains(scalar)
        }
    }
}

/// 收藏标签输入按空白拆分（与 Android `bookmarkTags` 一致）。
public func bookmarkTags(_ input: String) -> Set<String> {
    Set(input.split(whereSeparator: { $0.isWhitespace }).map(String.init).filter { !$0.isEmpty })
}

/// 收藏详情；`saved == nil` 表示服务端明确返回未收藏。
public struct BookmarkDetail: Equatable, Hashable, Sendable {
    public var saved: BookmarkSelection?
    public var suggestions: [String]

    public init(saved: BookmarkSelection?, suggestions: [String]) {
        self.saved = saved
        self.suggestions = suggestions
    }
}

/// 账号收藏标签及作品数。
public struct BookmarkTag: Equatable, Hashable, Sendable, Identifiable {
    public var name: String
    public var count: Int

    public var id: String { name }

    public init(name: String, count: Int) {
        self.name = name
        self.count = count
    }
}

/// 收藏接口的翻页游标（offset 或 max_bookmark_id）。
public struct BookmarkCursor: Equatable, Hashable, Sendable {
    public var offset: Int64?
    public var maxId: Int64?

    public init(offset: Int64? = nil, maxId: Int64? = nil) {
        self.offset = offset
        self.maxId = maxId
    }
}

public struct BookmarkWorksPage: Equatable, Sendable {
    public var items: [Illust]
    public var next: BookmarkCursor?

    public init(items: [Illust], next: BookmarkCursor?) {
        self.items = items
        self.next = next
    }
}

public struct BookmarkTagsPage: Equatable, Sendable {
    public var items: [BookmarkTag]
    public var next: BookmarkCursor?

    public init(items: [BookmarkTag], next: BookmarkCursor?) {
        self.items = items
        self.next = next
    }
}

public enum BookmarkError: Error, Equatable, Sendable, LocalizedError {
    case invalidQuery
    case invalidCursor
    case invalidResponse(String)

    public var errorDescription: String? {
        switch self {
        case .invalidQuery: return L10n.bookmarkInvalidBookmarkRequestParameters
        case .invalidCursor: return L10n.bookmarkInvalidBookmarkPaginationCursor
        case .invalidResponse(let reason): return reason
        }
    }
}

/// 账号收藏列表 / 标签列表请求参数与游标校验（对应原版 `BookmarkQuery`）。
public struct BookmarkQuery: Equatable, Hashable, Sendable {
    public let owner: Int64
    public let visibility: BookmarkVisibility
    public let tag: String?
    public let listTags: Bool

    public init(owner: Int64, visibility: BookmarkVisibility, tag: String? = nil, listTags: Bool = false) {
        self.owner = owner
        self.visibility = visibility
        self.tag = tag
        self.listTags = listTags
    }

    private var path: String {
        listTags ? "/v1/user/bookmark-tags/illust" : "/v1/user/bookmarks/illust"
    }

    public func url(cursor: BookmarkCursor? = nil) throws -> URL {
        guard owner > 0 else { throw BookmarkError.invalidQuery }
        if let tag {
            guard !listTags, !tag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw BookmarkError.invalidQuery
            }
        } else if listTags {
            // 列标签时不带 tag 参数。
        }
        guard var components = URLComponents(string: "https://app-api.pixiv.net" + path) else {
            throw BookmarkError.invalidQuery
        }
        var items: [URLQueryItem] = [
            URLQueryItem(name: "user_id", value: String(owner)),
            URLQueryItem(name: "restrict", value: visibility.rawValue),
        ]
        if !listTags {
            items.append(URLQueryItem(name: "filter", value: "for_android"))
        }
        if let tag {
            items.append(URLQueryItem(name: "tag", value: tag))
        }
        if let offset = cursor?.offset {
            items.append(URLQueryItem(name: "offset", value: String(offset)))
        }
        if let maxId = cursor?.maxId {
            items.append(URLQueryItem(name: "max_bookmark_id", value: String(maxId)))
        }
        components.queryItems = items
        guard let url = components.url else { throw BookmarkError.invalidQuery }
        return url
    }

    /// 只接受递进的数字游标；账号、可见性与标签必须与原请求一致。
    public func next(root: [String: Any], current: BookmarkCursor?) throws -> BookmarkCursor? {
        guard let rawValue = root["next_url"], !(rawValue is NSNull) else { return nil }
        guard let raw = rawValue as? String else { throw BookmarkError.invalidCursor }
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let prefix = "https://app-api.pixiv.net\(path)?"
        guard raw.hasPrefix(prefix),
              let components = URLComponents(string: raw),
              components.path == path,
              components.fragment == nil,
              components.user == nil,
              components.password == nil else {
            throw BookmarkError.invalidCursor
        }
        let queryItems = components.queryItems ?? []
        let names = queryItems.map(\.name)
        guard queryItems.count == Set(names).count else { throw BookmarkError.invalidCursor }

        func value(_ key: String) -> String? {
            queryItems.first(where: { $0.name == key })?.value
        }
        func matches(_ key: String, _ expected: String?) -> Bool {
            guard let actual = value(key) else { return true }
            return actual == expected
        }
        guard matches("user_id", String(owner)),
              matches("restrict", visibility.rawValue),
              matches("tag", tag) else {
            throw BookmarkError.invalidCursor
        }

        func number(_ key: String) throws -> Int64? {
            guard let raw = value(key) else { return nil }
            guard !raw.isEmpty, raw.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }),
                  let parsed = Int64(raw) else {
                throw BookmarkError.invalidCursor
            }
            return parsed
        }

        let offset = try number("offset")
        let maxId = try number("max_bookmark_id")
        guard offset != nil || maxId != nil else { throw BookmarkError.invalidCursor }
        if current?.maxId != nil, maxId == nil { throw BookmarkError.invalidCursor }
        if let maxId {
            guard maxId > 0 else { throw BookmarkError.invalidCursor }
            if let previous = current?.maxId, maxId >= previous {
                throw BookmarkError.invalidCursor
            }
        } else {
            guard let offset, offset > (current?.offset ?? 0) else {
                throw BookmarkError.invalidCursor
            }
        }
        return BookmarkCursor(offset: offset, maxId: maxId)
    }
}

/// 收藏接口 JSON 解析（只依赖 Foundation，可直接单测）。
public enum BookmarkParsers {

    public static func parseDetail(_ body: String) throws -> BookmarkDetail {
        let root = try rootObject(body)
        guard let detail = root["bookmark_detail"] as? [String: Any] else {
            throw BookmarkError.invalidResponse(L10n.bookmarkBookmarkDetailsMissing)
        }
        guard let exists = strictBool(detail["is_bookmarked"]) else {
            throw BookmarkError.invalidResponse(L10n.bookmarkBookmarkStatusMissing)
        }
        guard let tagValues = detail["tags"] as? [Any] else {
            throw BookmarkError.invalidResponse(L10n.bookmarkBookmarkTagsMissing)
        }
        var registered = Set<String>()
        var suggestions: [String] = []
        var seen = Set<String>()
        for element in tagValues {
            guard let item = element as? [String: Any] else {
                throw BookmarkError.invalidResponse(L10n.bookmarkInvalidBookmarkTagFormat)
            }
            guard let name = item["name"] as? String,
                  !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw BookmarkError.invalidResponse(L10n.bookmarkBookmarkTagNameIsEmpty)
            }
            guard let isRegistered = strictBool(item["is_registered"]) else {
                throw BookmarkError.invalidResponse(L10n.bookmarkBookmarkTagStateMissing)
            }
            if isRegistered { registered.insert(name) }
            if seen.insert(name).inserted { suggestions.append(name) }
        }
        guard exists else {
            guard registered.isEmpty else {
                throw BookmarkError.invalidResponse(L10n.bookmarkUnbookmarkedStateDoesnTMatch)
            }
            return BookmarkDetail(saved: nil, suggestions: suggestions)
        }
        guard let restrict = detail["restrict"] as? String,
              let visibility = BookmarkVisibility(rawValue: restrict) else {
            throw BookmarkError.invalidResponse(L10n.bookmarkInvalidBookmarkVisibility)
        }
        return BookmarkDetail(
            saved: BookmarkSelection(visibility: visibility, tags: registered),
            suggestions: suggestions
        )
    }

    public static func parseWorks(_ body: String) throws -> [Illust] {
        let root = try rootObject(body)
        return try parseWorks(root: root)
    }

    public static func parseTags(_ body: String) throws -> [BookmarkTag] {
        let root = try rootObject(body)
        return try parseTags(root: root)
    }

    public static func parseWorksPage(
        _ body: String,
        query: BookmarkQuery,
        current: BookmarkCursor?
    ) throws -> BookmarkWorksPage {
        let root = try rootObject(body)
        let items = try parseWorks(root: root)
        let next = try query.next(root: root, current: current)
        return BookmarkWorksPage(items: items, next: next)
    }

    public static func parseTagsPage(
        _ body: String,
        query: BookmarkQuery,
        current: BookmarkCursor?
    ) throws -> BookmarkTagsPage {
        let root = try rootObject(body)
        let items = try parseTags(root: root)
        let next = try query.next(root: root, current: current)
        return BookmarkTagsPage(items: items, next: next)
    }

    /// 收藏 / 删除收藏的表单参数（对应原版 `BookmarkApi.form`）。
    public static func form(id: Int64, target: BookmarkSelection?) throws -> [String: String] {
        guard id > 0 else { throw BookmarkError.invalidQuery }
        var form = ["illust_id": String(id)]
        if let target {
            guard target.valid else { throw BookmarkError.invalidQuery }
            form["restrict"] = target.visibility.rawValue
            if !target.tags.isEmpty {
                form["tags[]"] = target.tags.sorted().joined(separator: " ")
            }
        }
        return form
    }

    // MARK: - 内部解析

    private static func parseWorks(root: [String: Any]) throws -> [Illust] {
        guard let values = root["illusts"] as? [Any] else {
            throw BookmarkError.invalidResponse(L10n.bookmarkBookmarkedWorksListMissing)
        }
        var result: [Illust] = []
        var seen = Set<Int64>()
        for (index, element) in values.enumerated() {
            guard let item = element as? [String: Any] else {
                throw BookmarkError.invalidResponse(L10n.bookmarkInvalidBookmarkedWorksFormat)
            }
            if isHidden(item) { continue }
            if let user = item["user"] as? [String: Any], isHidden(user) { continue }
            let work = PixivParsers.parseAppIllust(item, rank: index + 1)
            guard work.id > 0 else {
                throw BookmarkError.invalidResponse(L10n.bookmarkBookmarkedWorkMissingId)
            }
            if seen.insert(work.id).inserted {
                result.append(work)
            }
        }
        return result
    }

    private static func parseTags(root: [String: Any]) throws -> [BookmarkTag] {
        guard let values = root["bookmark_tags"] as? [Any] else {
            throw BookmarkError.invalidResponse(L10n.bookmarkBookmarkTagListMissing)
        }
        var result: [BookmarkTag] = []
        var seen = Set<String>()
        for element in values {
            guard let item = element as? [String: Any] else {
                throw BookmarkError.invalidResponse(L10n.bookmarkInvalidBookmarkTagFormat)
            }
            guard let name = item["name"] as? String,
                  !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let count = intValue(item["count"]), count >= 0 else {
                throw BookmarkError.invalidResponse(L10n.bookmarkInvalidBookmarkTagData)
            }
            if seen.insert(name).inserted {
                result.append(BookmarkTag(name: name, count: count))
            }
        }
        return result
    }

    private static func rootObject(_ body: String) throws -> [String: Any] {
        guard let root = PixivParsers.parseObject(body) else {
            throw BookmarkError.invalidResponse(L10n.bookmarkInvalidBookmarkResponseFormat)
        }
        if let error = root["error"], !(error is NSNull) {
            if let flag = strictBool(error), !flag {
                return root
            }
            if let text = error as? String, text.isEmpty || text.lowercased() == "false" {
                return root
            }
            throw BookmarkError.invalidResponse(L10n.bookmarkBookmarkRequestFailed)
        }
        return root
    }

    private static func isHidden(_ obj: [String: Any]) -> Bool {
        let visible = text(obj, "visible").lowercased()
        if visible == "false" || visible == "0" { return true }
        let muted = text(obj, "is_muted").lowercased()
        if muted == "true" || muted == "1" { return true }
        let blocking = text(obj, "is_access_blocking_user").lowercased()
        if blocking == "true" || blocking == "1" { return true }
        return false
    }

    private static func text(_ obj: [String: Any], _ key: String) -> String {
        guard let value = obj[key], !(value is NSNull) else { return "" }
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }

    private static func intValue(_ value: Any?) -> Int? {
        guard let value, !(value is NSNull) else { return nil }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            return number.intValue
        }
        if let text = value as? String { return Int(text) }
        return nil
    }

    private static func strictBool(_ value: Any?) -> Bool? {
        guard let value, !(value is NSNull), let number = value as? NSNumber else { return nil }
        guard CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }
}
