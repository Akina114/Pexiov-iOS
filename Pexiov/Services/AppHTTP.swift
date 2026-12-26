import Foundation
import PexiovCore

/// 全应用网络会话的唯一出处（对齐原版 AppHttp.kt：共享连接池与超时口径）。
/// pixiv 接口与图片请求统一走 `ThrottledSession`：全应用共享并发上限、最小发起间隔与 429 冷却重试。
enum AppHTTP {
    /// 接口请求：connect 15s / read 20s。pixiv 主机（app-api / www / oauth）走 `.pixivAPI` 通道
    /// （2 路并发、250ms 间隔），pixivision 等其它站点走 `.web` 通道。
    static let session: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        return ThrottledSession(
            session: URLSession(configuration: config),
            laneResolver: { RequestLane.resolve($0.url) }
        )
    }()

    /// 原图下载 / 相册保存：一次性写出，不再配 URLCache（图片磁盘缓存统一由 `DiskImageCache` 管理）。
    static let imageSession: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 120
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return ThrottledSession(session: URLSession(configuration: config), lane: .pixivImage)
    }()

    /// 显示图片加载：不配 URLCache，磁盘缓存由 `DiskImageCache` 单独管理，避免同一张图存两份。
    static let cachedImageNetworkSession: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 120
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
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
        return ThrottledSession(session: URLSession(configuration: config), lane: .ai)
    }()
}
