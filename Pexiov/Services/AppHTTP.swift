import Foundation
import PexiovCore

/// 可被 `AppAPISession` 包装的底层会话。
protocol AppAPIDataSession: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension ThrottledSession: AppAPIDataSession {}

/// app-api 会话：遇到 OAuth `invalid_grant` 时强制续期一次并重试；
/// 续期失败（refresh_token 也失效）则提示重新登录，而不是误报代理异常。
final class AppAPISession: @unchecked Sendable {
    typealias RefreshResult = Result<String, Error>

    private let base: any AppAPIDataSession
    private let refresh: @Sendable () async -> RefreshResult

    init(
        base: any AppAPIDataSession,
        refresh: (@Sendable () async -> RefreshResult)? = nil
    ) {
        self.base = base
        self.refresh = refresh ?? { await AppAPISession.refreshAccountToken() }
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let (data, response) = try await base.data(for: request)
        guard Self.isAppAPI(request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 400,
              Self.isInvalidGrant(data) else {
            return (data, response)
        }
        switch await refresh() {
        case .success(let token):
            var retry = request
            retry.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let retried = try await base.data(for: retry)
            if let retryHTTP = retried.1 as? HTTPURLResponse,
               retryHTTP.statusCode == 400,
               Self.isInvalidGrant(retried.0) {
                throw PixivError.message(L10n.commonSignInExpiredPleaseSign)
            }
            return retried
        case .failure(let error):
            if Self.isInvalidGrant(error) {
                throw PixivError.message(L10n.commonSignInExpiredPleaseSign)
            }
            throw error
        }
    }

    static func refreshAccountToken() async -> RefreshResult {
        switch await AuthManager.shared.refreshAccount() {
        case .failure(let error):
            return .failure(error)
        case .success:
            if let token = await AuthManager.shared.accessToken(), !token.isEmpty {
                return .success(token)
            }
            return .failure(PixivError.message(L10n.commonSignInExpiredPleaseSign))
        }
    }

    private static func isAppAPI(_ request: URLRequest) -> Bool {
        request.url?.host?.lowercased() == "app-api.pixiv.net"
            && request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer ") == true
    }

    static func isInvalidGrant(_ data: Data) -> Bool {
        guard let text = String(data: data, encoding: .utf8) else { return false }
        return text.localizedCaseInsensitiveContains("invalid_grant")
    }

    static func isInvalidGrant(_ error: Error) -> Bool {
        let message: String
        if let pixiv = error as? PixivError {
            message = pixiv.message
        } else {
            message = error.localizedDescription
        }
        return message.localizedCaseInsensitiveContains("invalid_grant")
    }
}

/// 全应用网络会话的唯一出处（对齐原版 AppHttp.kt：共享连接池与超时口径）。
/// pixiv 接口与图片请求统一走 `ThrottledSession`：全应用共享并发上限、最小发起间隔与 429 冷却重试。
enum AppHTTP {
    /// 全应用统一的 `Accept-Language` 请求头（随当前归一化语言动态变化）。
    static var acceptLanguage: String {
        LanguageSettings.shared.currentResolved.acceptLanguage
    }

    /// 接口请求：connect 15s / read 20s。pixiv 主机（app-api / www / oauth）走 `.pixivAPI` 通道
    /// （2 路并发、250ms 间隔），pixivision 等其它站点走 `.web` 通道。
    static let session: AppAPISession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        let base = ThrottledSession(
            session: URLSession(configuration: config),
            laneResolver: { RequestLane.resolve($0.url) }
        )
        return AppAPISession(base: base)
    }()

    /// 图片加载与原图下载共用：不配 URLCache（磁盘缓存统一由 `DiskImageCache` 管理），
    /// 走 `.pixivImage` 节流通道，避免重复维护两套连接池。
    static let imageSession: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 120
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return ThrottledSession(session: URLSession(configuration: config), lane: .pixivImage)
    }()

    /// 网页接口共享 Cookie 会话，走 `.pixivAPI` 节流通道。
    static let webSession: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        return ThrottledSession(session: URLSession(configuration: config), lane: .pixivAPI)
    }()

    /// 动图元数据（app-api / 网页）与压缩包（i.pximg.net）按主机自动分流。
    static let ugoiraSession: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 120
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        return ThrottledSession(
            session: URLSession(configuration: config),
            laneResolver: { RequestLane.resolve($0.url) }
        )
    }()

    /// AI 翻译：长响应，read 120s / write 60s；走 `.ai` 通道（3 路并发，429 冷却后重试一次）。
    static let aiSession: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 240
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        return ThrottledSession(session: URLSession(configuration: config), lane: .ai)
    }()

    /// GitHub 更新检查等外部只读网页 / API：15s 请求 / 20s 资源超时，走 `.web` 通道，不带共享 Cookie。
    static let webPageSession: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 20
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.httpShouldSetCookies = false
        return ThrottledSession(session: URLSession(configuration: config), lane: .web)
    }()

    /// 清理旧版本 `imageSession` 遗留的 URLCache 磁盘缓存（升级后一次性释放约 256MB 上限的空间）。
    static func cleanLegacyCachesIfNeeded() {
        URLCache.shared.removeAllCachedResponses()
        let fm = FileManager.default
        guard let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let bundleID = Bundle.main.bundleIdentifier ?? "com.nexio.pixiv.ios"
        let legacy = caches.appendingPathComponent(bundleID, isDirectory: true)
        if fm.fileExists(atPath: legacy.path) {
            do {
                try fm.removeItem(at: legacy)
            } catch {
                AppLog.cache.error("legacy cache cleanup failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// 拉模型列表：30s 超时；同样走 `.ai` 通道。
    static let aiModelsSession: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        return ThrottledSession(session: URLSession(configuration: config), lane: .ai)
    }()
}
