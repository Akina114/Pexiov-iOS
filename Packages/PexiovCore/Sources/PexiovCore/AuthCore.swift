import Foundation
import CryptoKit

/// 登录令牌响应（pixiv OAuth）。
public struct AuthToken: Codable, Hashable, Sendable {
    public var accessToken: String
    public var refreshToken: String
    public var expiresIn: Int64
    public var userName: String
    public var userId: Int64
    public var isPremium: Bool
    /// 登录响应附带的账号资料（部分接口字段缺失时保留空值）。
    public var account: String
    public var email: String
    public var verified: Bool?
    public var rating: Int?
    public var avatarUrl: String

    public init(
        accessToken: String,
        refreshToken: String,
        expiresIn: Int64,
        userName: String,
        userId: Int64,
        isPremium: Bool,
        account: String = "",
        email: String = "",
        verified: Bool? = nil,
        rating: Int? = nil,
        avatarUrl: String = ""
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresIn = expiresIn
        self.userName = userName
        self.userId = userId
        self.isPremium = isPremium
        self.account = account
        self.email = email
        self.verified = verified
        self.rating = rating
        self.avatarUrl = avatarUrl
    }
}

/// pixiv OAuth 纯逻辑：PKCE、登录地址、请求头签名、令牌解析。
/// 凭据来自 Pixiv Android 客户端公开常量（与 Android 原版 AuthManager.kt 一致）。
public enum AuthCore {

    public static let clientId = "MOBrBDS8blbauoSck0ZfDbtuzpyT"
    public static let clientSecret = "lsACyCD94FhDUtGTXi3QzcFE2uU1hqtDaKeqrdwj"
    public static let hashSalt = "28c1fdd170a5204386cb1313c7077b34f83e4aaf4aa829ce78c231e05b0bae2c"
    public static let redirectUri = "https://app-api.pixiv.net/web/v1/users/auth/pixiv/callback"
    public static let appUA = "PixivAndroidApp/5.0.234 (Android 14; Pixel 8)"
    public static let tokenUrl = "https://oauth.secure.pixiv.net/auth/token"
    public static let loginBase = "https://app-api.pixiv.net/web/v1/login"
    public static let callbackScheme = "pixiv"

    public static let userAgentsDesktop =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
        "(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    public static let userAgentsMobile =
        "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 " +
        "(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36"

    /// 生成 48 字节随机数的 base64url（无填充）code_verifier。
    public static func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 48)
        var rng = SystemRandomNumberGenerator()
        for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255, using: &rng) }
        return base64URL(Data(bytes))
    }

    /// SHA-256(verifier) 的 base64url（无填充）code_challenge。
    public static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URL(Data(digest))
    }

    public static func buildLoginUrl(challenge: String) -> String {
        "\(loginBase)?code_challenge=\(challenge)&code_challenge_method=S256&client=pixiv-android"
    }

    public static func buildLoginUrl(verifier: String) -> String {
        buildLoginUrl(challenge: codeChallenge(for: verifier))
    }

    /// `yyyy-MM-dd'T'HH:mm:ss+00:00`（UTC）。
    public static func clientTime(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'+00:00'"
        return formatter.string(from: date)
    }

    /// MD5(time + HASH_SALT) 小写十六进制。
    public static func clientHash(time: String) -> String {
        let digest = Insecure.MD5.hash(data: Data((time + hashSalt).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// 授权码换令牌的表单体。
    public static func exchangeForm(code: String, verifier: String) -> [String: String] {
        [
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "client_id": clientId,
            "client_secret": clientSecret,
            "redirect_uri": redirectUri,
            "include_policy": "true",
        ]
    }

    /// refresh_token 续期的表单体。
    public static func refreshForm(refreshToken: String) -> [String: String] {
        [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": clientId,
            "client_secret": clientSecret,
            "include_policy": "true",
        ]
    }

    /// 把表单字典编码成 application/x-www-form-urlencoded。
    public static func formEncode(_ params: [String: String]) -> String {
        params.keys.sorted().map { key in
            "\(PixivUrls.encode(key))=\(PixivUrls.encode(params[key] ?? ""))"
        }.joined(separator: "&")
    }

    /// 解析令牌响应（`response` 或顶层字段；缺 access_token / refresh_token 抛错）。
    public static func parseTokenResponse(_ data: Data) throws -> AuthToken {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw PixivError.message(L10n.commonResponseIsNotJson)
        }
        let node = (root["response"] as? [String: Any]) ?? root
        guard let access = node["access_token"] as? String, !access.isEmpty else {
            throw PixivError.message(L10n.authResponseIsMissingAccessToken)
        }
        guard let refresh = node["refresh_token"] as? String, !refresh.isEmpty else {
            throw PixivError.message(L10n.authResponseIsMissingRefreshToken)
        }
        var expiresIn: Int64 = 3600
        if let raw = node["expires_in"], !(raw is NSNull),
           let num = raw as? NSNumber {
            expiresIn = num.int64Value
        }
        let user = node["user"] as? [String: Any]
        let name = user.map { PixivParsers.stringOrEmpty($0, "name") } ?? ""
        let id = (user.map { PixivParsers.stringOrEmpty($0, "id") } ?? "").flatMap { Int64($0) } ?? 0
        let premium: Bool
        if let raw = user?["is_premium"], !(raw is NSNull), let b = raw as? Bool {
            premium = b
        } else {
            premium = false
        }
        let info = user.map { AccountInfo.read(user: $0, expiresAt: 0, method: "") }
        let avatar: String = {
            guard let images = user?["profile_image_urls"] as? [String: Any] else { return "" }
            let medium = PixivParsers.stringOrEmpty(images, "medium")
            return medium.isEmpty ? PixivParsers.stringOrEmpty(images, "px_170x170") : medium
        }()
        return AuthToken(
            accessToken: access,
            refreshToken: refresh,
            expiresIn: expiresIn,
            userName: name,
            userId: id,
            isPremium: premium,
            account: info?.handle ?? "",
            email: info?.email ?? "",
            verified: info?.verified,
            rating: info?.rating,
            avatarUrl: avatar
        )
    }

    /// 从登录回调 URL 里取 `code` 查询参数。
    public static func extractCode(from callbackURL: URL) -> String? {
        guard let comps = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false) else { return nil }
        return comps.queryItems?.first(where: { $0.name == "code" })?.value
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
