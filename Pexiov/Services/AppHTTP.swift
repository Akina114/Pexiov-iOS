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

    /// 图片下载：带 URLCache 的独立会话（Referer 由调用方逐请求注入），走 `.pixivImage` 通道。
    static let imageSession: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 120
        config.urlCache = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 256 * 1024 * 1024)
        config.requestCachePolicy = .returnCacheDataElseLoad
        return ThrottledSession(session: URLSession(configuration: config), lane: .pixivImage)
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

    /// 拉模型列表：30s 超时；同样走 `.ai` 通道。
    static let aiModelsSession: ThrottledSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        return ThrottledSession(session: URLSession(configuration: config), lane: .ai)
    }()
}
