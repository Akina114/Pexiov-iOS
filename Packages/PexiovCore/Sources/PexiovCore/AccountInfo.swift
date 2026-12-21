import Foundation

/// 账号私有资料（取自当前账号的 OAuth 响应；缺失时不猜测权限）。
public struct AccountInfo: Codable, Equatable, Sendable {
    public var handle: String
    public var email: String
    public var verified: Bool?
    public var rating: Int?
    public var premium: Bool?
    public var expiresAt: Int64
    public var method: String

    public init(
        handle: String = "",
        email: String = "",
        verified: Bool? = nil,
        rating: Int? = nil,
        premium: Bool? = nil,
        expiresAt: Int64 = 0,
        method: String = ""
    ) {
        self.handle = handle
        self.email = email
        self.verified = verified
        self.rating = rating
        self.premium = premium
        self.expiresAt = expiresAt
        self.method = method
    }

    public var maskedEmail: String {
        guard email.contains("@"), let domain = email.split(separator: "@").last else { return "" }
        return "••••••••@\(domain)"
    }

    public static func read(
        user: [String: Any],
        expiresAt: Int64,
        method: String,
        previous: AccountInfo? = nil
    ) -> AccountInfo {
        func value(_ key: String) -> String? {
            guard let raw = user[key], !(raw is NSNull) else { return nil }
            let text: String
            if let string = raw as? String {
                text = string
            } else if let number = raw as? NSNumber {
                if CFGetTypeID(number) == CFBooleanGetTypeID() {
                    text = number.boolValue ? "true" : "false"
                } else {
                    text = number.stringValue
                }
            } else {
                return nil
            }
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func flag(_ key: String) -> Bool? {
            guard let text = value(key)?.lowercased() else { return nil }
            switch text {
            case "true", "1": return true
            case "false", "0": return false
            default: return nil
            }
        }
        let mail = (value("mail_address") ?? value("email") ?? previous?.email) ?? ""
        let verified = flag("is_mail_authorized")
            ?? flag("is_email_verified")
            ?? (previous?.email == mail ? previous?.verified : nil)
        var handle = (value("account") ?? previous?.handle) ?? ""
        if handle.hasPrefix("@") { handle.removeFirst() }
        let rating: Int?
        if user.keys.contains("x_restrict") {
            if let text = value("x_restrict"), let parsed = Int(text), (0...2).contains(parsed) {
                rating = parsed
            } else {
                rating = nil
            }
        } else {
            rating = previous?.rating
        }
        let premium = flag("is_premium") ?? previous?.premium
        return AccountInfo(
            handle: handle,
            email: mail,
            verified: verified,
            rating: rating,
            premium: premium,
            expiresAt: expiresAt,
            method: method
        )
    }
}
