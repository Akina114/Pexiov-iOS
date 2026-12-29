import CoreFoundation
import Foundation

public struct WorkComment: Hashable, Sendable, Identifiable {
    public var id: Int64
    public var userId: Int64
    public var userName: String
    public var isDeletedUser: Bool
    public var avatarUrl: String
    public var text: String
    public var date: String
    public var hasReplies: Bool
    public var replyToName: String?
    public var stampId: String?
    public var editable: Bool

    /// 展示层用户名：服务端返回空名时按指定语言回退到已注销 / 匿名占位文案。
    public func displayName(language: ResolvedLanguage) -> String {
        if !userName.isEmpty { return userName }
        let key = isDeletedUser ? "comment.deactivated_user" : "comment.anonymous_user"
        return I18n.translate(key, resolved: language)
    }

    /// 展示层用户名：服务端返回空名时按当前界面语言回退到已注销 / 匿名占位文案。
    public var displayName: String {
        if !userName.isEmpty { return userName }
        return isDeletedUser ? L10n.commentDeactivatedUser : L10n.commentAnonymousUser
    }

    public init(
        id: Int64,
        userId: Int64 = 0,
        userName: String = "",
        isDeletedUser: Bool = false,
        avatarUrl: String = "",
        text: String = "",
        date: String = "",
        hasReplies: Bool = false,
        replyToName: String? = nil,
        stampId: String? = nil,
        editable: Bool = false
    ) {
        self.id = id
        self.userId = userId
        self.userName = userName
        self.isDeletedUser = isDeletedUser
        self.avatarUrl = avatarUrl
        self.text = text
        self.date = date
        self.hasReplies = hasReplies
        self.replyToName = replyToName
        self.stampId = stampId
        self.editable = editable
    }
}

public struct CommentsPage: Hashable, Sendable {
    public var items: [WorkComment]
    public var hasNext: Bool

    public init(items: [WorkComment], hasNext: Bool = false) {
        self.items = items
        self.hasNext = hasNext
    }
}

public struct StampSeries: Hashable, Sendable, Identifiable {
    public var slug: String
    public var name: String
    public var stamps: [String]

    public var id: String { slug.isEmpty ? name : slug }

    public init(slug: String, name: String, stamps: [String]) {
        self.slug = slug
        self.name = name
        self.stamps = stamps
    }
}

/// 评论读取解析（`/ajax/{illusts|novels}/comments/roots|replies`）与贴纸清单解析。
public enum CommentParsers {
    public static let maxLength = 140

    public static func stampURL(_ stampId: String) -> String? {
        let trimmed = stampId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
        guard trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: allowed) else {
            return nil
        }
        return "https://s.pximg.net/common/images/stamp/generated-stamps/\(encoded)_s.jpg"
    }

    public static func parseComments(_ body: String) -> CommentsPage? {
        guard let root = PixivParsers.parseObject(body) else { return nil }
        if bool(root["error"]) == true { return nil }
        guard let payload = root["body"] as? [String: Any],
              let array = payload["comments"] as? [Any] else { return nil }
        var items: [WorkComment] = []
        for element in array {
            guard let obj = element as? [String: Any],
                  let id = int64(obj["id"]), id > 0 else { continue }
            let userName = text(obj["userName"]).trimmingCharacters(in: .whitespacesAndNewlines)
            let isDeletedUser = bool(obj["isDeletedUser"]) == true
            let replyTo = text(obj["replyToUserName"]).trimmingCharacters(in: .whitespacesAndNewlines)
            let stamp = text(obj["stampId"]).trimmingCharacters(in: .whitespacesAndNewlines)
            items.append(WorkComment(
                id: id,
                userId: int64(obj["userId"]) ?? 0,
                userName: userName,
                isDeletedUser: isDeletedUser,
                avatarUrl: text(obj["img"]),
                text: text(obj["comment"]),
                date: text(obj["commentDate"]),
                hasReplies: bool(obj["hasReplies"]) ?? false,
                replyToName: replyTo.isEmpty ? nil : replyTo,
                stampId: stamp.isEmpty ? nil : stamp,
                editable: bool(obj["editable"]) ?? false
            ))
        }
        let hasNext = bool(payload["hasNext"]) ?? bool(root["hasNext"]) ?? false
        return CommentsPage(items: items, hasNext: hasNext)
    }

    public static func parseStamps(_ body: String) -> [StampSeries] {
        guard let root = PixivParsers.parseObject(body),
              let payload = root["body"] as? [String: Any],
              let status = payload["user_status"] as? [String: Any],
              let array = status["stamp_series"] as? [Any] else { return [] }
        var out: [StampSeries] = []
        for element in array {
            guard let obj = element as? [String: Any] else { continue }
            let slug = text(obj["slug"])
            let name = text(obj["name"])
            let stamps = (obj["stamps"] as? [Any] ?? []).compactMap { raw -> String? in
                if let s = raw as? String {
                    let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                }
                if let n = raw as? NSNumber {
                    if CFGetTypeID(n) == CFBooleanGetTypeID() { return nil }
                    return n.stringValue
                }
                return nil
            }
            guard !stamps.isEmpty else { continue }
            out.append(StampSeries(slug: slug, name: name.isEmpty ? slug : name, stamps: stamps))
        }
        return out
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

    private static func int64(_ value: Any?) -> Int64? {
        guard let value, !(value is NSNull) else { return nil }
        if let string = value as? String { return Int64(string.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            return number.int64Value
        }
        return nil
    }

    private static func bool(_ value: Any?) -> Bool? {
        guard let value, !(value is NSNull) else { return nil }
        if let flag = value as? Bool { return flag }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue }
            return number.intValue != 0
        }
        if let string = value as? String {
            let lower = string.lowercased()
            if lower == "true" || lower == "1" { return true }
            if lower == "false" || lower == "0" { return false }
        }
        return nil
    }
}
