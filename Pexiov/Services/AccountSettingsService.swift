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

    private func set(urlString: String, key: String, value: String) async -> Result<Void, Error> {
        guard let token = await AuthManager.shared.accessToken(), !token.isEmpty else {
            return .failure(PixivError.message(I18n.t("未登录")))
        }
        guard let url = URL(string: urlString) else {
            return .failure(PixivError.message(I18n.t("地址无效")))
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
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
