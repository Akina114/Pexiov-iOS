import Foundation
import PexiovCore

/// 账号侧内容过滤设置同步（对应原版 `data/AccountSettings.kt`）：
/// 改的是 pixiv 账号设置，会影响网页与官方 App 的表现。
actor AccountSettingsService {
    static let shared = AccountSettingsService()

    private let session = AppHTTP.session
    private static let appUA = AuthCore.appUA

    func setShowAi(_ enabled: Bool) async -> Result<Void, Error> {
        await set(urlString: "https://app-api.pixiv.net/v1/user/ai-show-settings/edit", key: "show_ai", value: enabled ? "true" : "false")
    }

    func setRestrictedMode(_ enabled: Bool) async -> Result<Void, Error> {
        await set(
            urlString: "https://app-api.pixiv.net/v1/user/restricted-mode-settings",
            key: "is_restricted_mode_enabled",
            value: enabled ? "true" : "false"
        )
    }

    /// 网页「设置 → 浏览设置」的年龄限制档位：0 隐藏 R-18/R-18G，1 显示 R-18，2 连 R-18G 也显示。
    /// 需要应用内网页登录态（Cookie + CSRF）。
    func setViewingRestrict(_ level: Int) async -> Result<Void, Error> {
        let value = min(max(level, 0), 2)
        do {
            try await PixivWebSession.shared.postJSON(
                path: "/ajax/settings/user_x_restrict",
                referer: "https://www.pixiv.net/settings/viewing",
                body: { _ in "{\"userXRestrict\":\(value)}" }
            )
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    /// 读账号当前年龄限制档位（需要应用内网页登录态）。
    func viewingRestrict() async -> Result<Int, Error> {
        do {
            let body = try await PixivWebSession.shared.getText(
                "https://www.pixiv.net/ajax/settings/self",
                referer: "https://www.pixiv.net/settings/viewing",
                accept: "application/json"
            )
            guard let data = body.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let status = (root["body"] as? [String: Any])?["user_status"] as? [String: Any],
                  let raw = status["user_x_restrict"] else {
                throw PixivWebError(message: L10n.accountFailedToReadAccountViewing, needLogin: false)
            }
            let text: String
            if let value = raw as? String { text = value }
            else if let value = raw as? NSNumber { text = value.stringValue }
            else { throw PixivWebError(message: L10n.accountFailedToReadAccountViewing, needLogin: false) }
            guard let level = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                throw PixivWebError(message: L10n.accountFailedToReadAccountViewing, needLogin: false)
            }
            return .success(min(max(level, 0), 2))
        } catch {
            return .failure(error)
        }
    }

    private func set(urlString: String, key: String, value: String) async -> Result<Void, Error> {
        guard let token = await AuthManager.shared.accessToken(), !token.isEmpty else {
            return .failure(PixivError.message(L10n.commonNotSignedIn))
        }
        guard let url = URL(string: urlString) else {
            return .failure(PixivError.message(L10n.commonInvalidUrl))
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(AuthCore.formEncode([key: value]).utf8)
        do {
            let (_, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else { throw PixivError.http(code) }
            return .success(())
        } catch {
            return .failure(error)
        }
    }
}
