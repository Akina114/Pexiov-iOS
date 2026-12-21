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

    private let defaults = UserDefaults.standard
    private var codeVerifier = ""
    private var webAuthSession: ASWebAuthenticationSession?
    private var refreshTask: Task<String?, Never>?
    private let presenter = WebAuthPresenter()

    private init() {
        let refresh = KeychainStore.string(forKey: PrefsKeys.kcRefreshToken) ?? ""
        isLoggedIn = !refresh.isEmpty
        userName = defaults.string(forKey: PrefsKeys.userName) ?? ""
        userId = Int64(defaults.string(forKey: PrefsKeys.userId) ?? "") ?? 0
        isPremium = defaults.bool(forKey: PrefsKeys.isPremium)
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
            return .failure(PixivError.message("登录地址无效"))
        }
        let callback: URL?
        do {
            callback = try await startWebAuth(url: url)
        } catch {
            return .failure(error)
        }
        guard let callback, let code = AuthCore.extractCode(from: callback) else {
            return .failure(PixivError.message("登录失败，请重试"))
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
                        continuation.resume(throwing: PixivError.message("已取消登录"))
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
                continuation.resume(throwing: PixivError.message("无法打开登录页"))
            }
        }
    }

    /// 授权码换令牌。
    func exchangeCode(_ code: String) async -> Result<Void, Error> {
        do {
            let form = AuthCore.exchangeForm(code: code, verifier: codeVerifier)
            let token = try await postToken(form: form)
            storeToken(token)
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// 读取当前账号最新会员状态，不把本地缓存当作权限真相（对齐原版 refreshPremiumStatus）。
    func refreshPremiumStatus() async -> Bool? {
        guard isLoggedIn, let token = await accessToken(), userId > 0 else { return nil }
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
            defaults.set(premium, forKey: PrefsKeys.isPremium)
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
                return nil
            }
        }
        refreshTask = task
        let result = await task.value
        refreshTask = nil
        return result
    }

    func logout() {
        KeychainStore.delete(PrefsKeys.kcAccessToken)
        KeychainStore.delete(PrefsKeys.kcRefreshToken)
        KeychainStore.delete(PrefsKeys.kcExpiresAt)
        defaults.removeObject(forKey: PrefsKeys.userName)
        defaults.removeObject(forKey: PrefsKeys.userId)
        defaults.removeObject(forKey: PrefsKeys.isPremium)
        isLoggedIn = false
        userName = ""
        userId = 0
        isPremium = false
    }

    private func postToken(form: [String: String]) async throws -> AuthToken {
        guard let url = URL(string: AuthCore.tokenUrl) else {
            throw PixivError.message("登录地址无效")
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
            throw PixivError.message("登录失败 HTTP \(code): \(String(text.prefix(200)))")
        }
        return try AuthCore.parseTokenResponse(data)
    }

    private func storeToken(_ token: AuthToken) {
        let expiresAt = Int64(Date().timeIntervalSince1970 * 1000) + token.expiresIn * 1000
        KeychainStore.set(token.accessToken, forKey: PrefsKeys.kcAccessToken)
        KeychainStore.set(token.refreshToken, forKey: PrefsKeys.kcRefreshToken)
        KeychainStore.set(expiresAt, forKey: PrefsKeys.kcExpiresAt)
        defaults.set(token.userName, forKey: PrefsKeys.userName)
        defaults.set(String(token.userId), forKey: PrefsKeys.userId)
        defaults.set(token.isPremium, forKey: PrefsKeys.isPremium)
        isLoggedIn = true
        userName = token.userName
        userId = token.userId
        isPremium = token.isPremium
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
