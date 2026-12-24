import Combine
import Foundation
import AuthenticationServices
import UIKit
import PexiovCore

/// pixiv OAuth：ASWebAuthenticationSession 走 PKCE 登录 + refresh_token 续期。
/// 凭据与签名常量来自 Core 的 AuthCore（对齐 Android 原版 AuthManager.kt）。
/// 令牌只存 Keychain，不写偏好、不进日志。
@MainActor
final class AuthManager: ObservableObject {
    static let shared = AuthManager()

    @Published private(set) var isLoggedIn = false
    @Published private(set) var userName = ""
    @Published private(set) var userId: Int64 = 0
    @Published private(set) var isPremium = false
    @Published private(set) var accountInfo = AccountInfo()
    @Published private(set) var userAvatar = ""

    private let defaults = UserDefaults.standard
    private var codeVerifier = ""
    private var webAuthSession: ASWebAuthenticationSession?
    private var refreshTask: Task<String?, Never>?
    private var premiumRefreshAt: Date?
    private let presenter = WebAuthPresenter()

    private init() {
        let refresh = KeychainStore.string(forKey: PrefsKeys.kcRefreshToken) ?? ""
        isLoggedIn = !refresh.isEmpty
        userName = defaults.string(forKey: PrefsKeys.userName) ?? ""
        userId = Int64(defaults.string(forKey: PrefsKeys.userId) ?? "") ?? 0
        isPremium = defaults.bool(forKey: PrefsKeys.isPremium)
        let verifiedRaw = defaults.string(forKey: PrefsKeys.accountVerified)
        accountInfo = AccountInfo(
            handle: defaults.string(forKey: PrefsKeys.accountHandle) ?? "",
            email: KeychainStore.string(forKey: PrefsKeys.kcAccountEmail) ?? "",
            verified: verifiedRaw == "true" ? true : (verifiedRaw == "false" ? false : nil),
            rating: defaults.object(forKey: PrefsKeys.accountRating) == nil
                ? nil
                : defaults.integer(forKey: PrefsKeys.accountRating),
            premium: defaults.object(forKey: PrefsKeys.isPremium) == nil ? nil : isPremium,
            expiresAt: KeychainStore.int64(forKey: PrefsKeys.kcExpiresAt),
            method: defaults.string(forKey: PrefsKeys.accountLoginMethod) ?? ""
        )
        userAvatar = defaults.string(forKey: PrefsKeys.userAvatar) ?? ""
    }

    /// 生成 PKCE 并返回登录地址。
    func buildLoginUrl() -> String {
        let verifier = AuthCore.generateCodeVerifier()
        codeVerifier = verifier
        return AuthCore.buildLoginUrl(verifier: verifier)
    }

    /// 用 ASWebAuthenticationSession 打开 pixiv 登录页，截获 `pixiv://` 回调里的 code 后换令牌。
    func login() async -> Result<Void, Error> {
        let urlString = buildLoginUrl()
        guard let url = URL(string: urlString) else {
            return .failure(PixivError.message(I18n.t("登录地址无效")))
        }
        let callback: URL?
        do {
            callback = try await startWebAuth(url: url)
        } catch {
            return .failure(error)
        }
        guard let callback, let code = AuthCore.extractCode(from: callback) else {
            return .failure(PixivError.message(I18n.t("登录失败，请重试")))
        }
        return await exchangeCode(code)
    }

    private func startWebAuth(url: URL) async throws -> URL? {
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL?, Error>) in
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: AuthCore.callbackScheme
            ) { callbackURL, error in
                if let error {
                    if let asError = error as? ASWebAuthenticationSessionError, asError.code == .canceledLogin {
                        continuation.resume(throwing: PixivError.message(I18n.t("已取消登录")))
                    } else {
                        continuation.resume(throwing: error)
                    }
                    return
                }
                continuation.resume(returning: callbackURL)
            }
            session.presentationContextProvider = presenter
            session.prefersEphemeralWebBrowserSession = false
            self.webAuthSession = session
            if !session.start() {
                self.webAuthSession = nil
                continuation.resume(throwing: PixivError.message(I18n.t("无法打开登录页")))
            }
        }
    }

    /// 授权码换令牌。
    func exchangeCode(_ code: String) async -> Result<Void, Error> {
        do {
            let form = AuthCore.exchangeForm(code: code, verifier: codeVerifier)
            let token = try await postToken(form: form)
            storeToken(token, method: "web")
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// 读取当前账号最新会员状态，不把本地缓存当作权限真相（对齐原版 refreshPremiumStatus）。
    /// 60 秒内复用刚拉到的结果，避免每次搜索都额外打一次 user/detail。
    func refreshPremiumStatus() async -> Bool? {
        guard isLoggedIn, let token = await accessToken(), userId > 0 else { return nil }
        if let at = premiumRefreshAt, Date().timeIntervalSince(at) < 60 { return isPremium }
        guard let url = URL(string: "https://app-api.pixiv.net/v1/user/detail?user_id=\(userId)&filter=for_android") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.setValue(AuthCore.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await AppHTTP.session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            let user = (root["user"] as? [String: Any])
                ?? ((root["response"] as? [String: Any])?["user"] as? [String: Any])
            guard let raw = user?["is_premium"] else { return nil }
            let premium: Bool
            if let value = raw as? Bool {
                premium = value
            } else if let value = raw as? NSNumber {
                premium = value.boolValue
            } else if let value = raw as? String {
                let lowered = value.lowercased()
                premium = lowered == "true" || lowered == "1"
            } else {
                return nil
            }
            isPremium = premium
            premiumRefreshAt = Date()
            defaults.set(premium, forKey: PrefsKeys.isPremium)
            var updated = accountInfo
            updated.premium = premium
            updated.expiresAt = KeychainStore.int64(forKey: PrefsKeys.kcExpiresAt)
            accountInfo = updated
            return premium
        } catch {
            return nil
        }
    }

    /// access_token 过期前自动续期；返回可用 token 或 nil。
    func accessToken() async -> String? {
        let refresh = KeychainStore.string(forKey: PrefsKeys.kcRefreshToken) ?? ""
        guard !refresh.isEmpty else { return nil }
        let expiresAt = KeychainStore.int64(forKey: PrefsKeys.kcExpiresAt)
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        if let cached = KeychainStore.string(forKey: PrefsKeys.kcAccessToken),
           !cached.isEmpty,
           nowMs < expiresAt - 120_000 {
            return cached
        }
        if let task = refreshTask {
            return await task.value
        }
        let task = Task<String?, Never> { [weak self] in
            guard let self else { return nil }
            do {
                let token = try await self.postToken(form: AuthCore.refreshForm(refreshToken: refresh))
                self.storeToken(token)
                return token.accessToken
            } catch {
                if let pe = error as? PixivError,
                   pe.message.contains("invalid_grant") || pe.message.contains("Invalid refresh token"),
                   KeychainStore.string(forKey: PrefsKeys.kcRefreshToken) == refresh {
                    self.logout()
                }
                return nil
            }
        }
        refreshTask = task
        let result = await task.value
        refreshTask = nil
        return result
    }

    /// 当前保存的 Refresh Token（仅登录状态可导出）。
    func exportRefreshToken() -> String {
        guard isLoggedIn else { return "" }
        return KeychainStore.string(forKey: PrefsKeys.kcRefreshToken) ?? ""
    }

    /// 用 Refresh Token 直接登录（也用于切换账号）。
    func loginWithRefreshToken(_ raw: String) async -> Result<Void, Error> {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, !cleaned.contains(where: { $0.isWhitespace }) else {
            return .failure(PixivError.message(I18n.t("请输入完整的 Refresh Token")))
        }
        do {
            let token = try await postToken(form: AuthCore.refreshForm(refreshToken: cleaned))
            storeToken(token, method: "token")
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// 主动换一枚新凭证（会轮换 refresh token）；失败时旧令牌仍可用。
    func refreshAccount() async -> Result<Void, Error> {
        guard isLoggedIn else { return .failure(PixivError.message(I18n.t("未登录"))) }
        if let task = refreshTask {
            _ = await task.value
        }
        let refresh = KeychainStore.string(forKey: PrefsKeys.kcRefreshToken) ?? ""
        guard !refresh.isEmpty else {
            return .failure(PixivError.message(I18n.t("令牌不可用，请重新登录")))
        }
        do {
            let token = try await postToken(form: AuthCore.refreshForm(refreshToken: refresh))
            guard isLoggedIn else { return .failure(PixivError.message(I18n.t("账号已退出登录"))) }
            storeToken(token)
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    func rememberAvatar(uid: Int64, url: String) {
        guard isLoggedIn, uid == userId, !url.isEmpty, url != userAvatar else { return }
        defaults.set(url, forKey: PrefsKeys.userAvatar)
        userAvatar = url
    }

    func logout() {
        KeychainStore.delete(PrefsKeys.kcAccessToken)
        KeychainStore.delete(PrefsKeys.kcRefreshToken)
        KeychainStore.delete(PrefsKeys.kcExpiresAt)
        KeychainStore.delete(PrefsKeys.kcAccountEmail)
        defaults.removeObject(forKey: PrefsKeys.userName)
        defaults.removeObject(forKey: PrefsKeys.userId)
        defaults.removeObject(forKey: PrefsKeys.isPremium)
        defaults.removeObject(forKey: PrefsKeys.accountHandle)
        defaults.removeObject(forKey: PrefsKeys.accountVerified)
        defaults.removeObject(forKey: PrefsKeys.accountRating)
        defaults.removeObject(forKey: PrefsKeys.accountLoginMethod)
        defaults.removeObject(forKey: PrefsKeys.userAvatar)
        isLoggedIn = false
        userName = ""
        userId = 0
        isPremium = false
        premiumRefreshAt = nil
        accountInfo = AccountInfo()
        userAvatar = ""
    }

    private func postToken(form: [String: String]) async throws -> AuthToken {
        guard let url = URL(string: AuthCore.tokenUrl) else {
            throw PixivError.message(I18n.t("登录地址无效"))
        }
        let time = AuthCore.clientTime()
        let hash = AuthCore.clientHash(time: time)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(AuthCore.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue(time, forHTTPHeaderField: "X-Client-Time")
        request.setValue(hash, forHTTPHeaderField: "X-Client-Hash")
        request.setValue("android", forHTTPHeaderField: "App-OS")
        request.setValue("14", forHTTPHeaderField: "App-OS-Version")
        request.setValue("5.0.234", forHTTPHeaderField: "App-Version")
        request.httpBody = Data(AuthCore.formEncode(form).utf8)
        let (data, response) = try await AppHTTP.session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw PixivError.message(I18n.f("登录失败 HTTP {0}: {1}", String(describing: code), String(describing: String(text.prefix(200)))))
        }
        return try AuthCore.parseTokenResponse(data)
    }

    private func storeToken(_ token: AuthToken, method: String? = nil) {
        let expiresAt = Int64(Date().timeIntervalSince1970 * 1000) + token.expiresIn * 1000
        let sameAccount = isLoggedIn && token.userId == userId
        let previous = sameAccount ? accountInfo : nil
        let handle = token.account.isEmpty ? (previous?.handle ?? "") : token.account
        let mail = token.email.isEmpty ? (previous?.email ?? "") : token.email
        let verified = token.verified ?? (previous?.email == mail ? previous?.verified : nil)
        let rating = token.rating ?? previous?.rating
        let loginMethod = method ?? previous?.method ?? accountInfo.method
        let avatar = token.avatarUrl.isEmpty ? (sameAccount ? userAvatar : "") : token.avatarUrl
        let info = AccountInfo(
            handle: handle,
            email: mail,
            verified: verified,
            rating: rating,
            premium: token.isPremium,
            expiresAt: expiresAt,
            method: loginMethod
        )

        KeychainStore.set(token.accessToken, forKey: PrefsKeys.kcAccessToken)
        KeychainStore.set(token.refreshToken, forKey: PrefsKeys.kcRefreshToken)
        KeychainStore.set(expiresAt, forKey: PrefsKeys.kcExpiresAt)
        if mail.isEmpty {
            KeychainStore.delete(PrefsKeys.kcAccountEmail)
        } else {
            KeychainStore.set(mail, forKey: PrefsKeys.kcAccountEmail)
        }
        defaults.set(token.userName, forKey: PrefsKeys.userName)
        defaults.set(String(token.userId), forKey: PrefsKeys.userId)
        defaults.set(token.isPremium, forKey: PrefsKeys.isPremium)
        defaults.set(handle, forKey: PrefsKeys.accountHandle)
        if let verified {
            defaults.set(verified ? "true" : "false", forKey: PrefsKeys.accountVerified)
        } else {
            defaults.removeObject(forKey: PrefsKeys.accountVerified)
        }
        if let rating {
            defaults.set(rating, forKey: PrefsKeys.accountRating)
        } else {
            defaults.removeObject(forKey: PrefsKeys.accountRating)
        }
        defaults.set(loginMethod, forKey: PrefsKeys.accountLoginMethod)
        if avatar.isEmpty {
            defaults.removeObject(forKey: PrefsKeys.userAvatar)
        } else {
            defaults.set(avatar, forKey: PrefsKeys.userAvatar)
        }
        isLoggedIn = true
        userName = token.userName
        userId = token.userId
        isPremium = token.isPremium
        premiumRefreshAt = Date()
        accountInfo = info
        userAvatar = avatar
    }
}

@MainActor
final class WebAuthPresenter: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let keyWindow = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow }) {
            return keyWindow
        }
        if let scene = scenes.first {
            return UIWindow(windowScene: scene)
        }
        return ASPresentationAnchor()
    }
}
