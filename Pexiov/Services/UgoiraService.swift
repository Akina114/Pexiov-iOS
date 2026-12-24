import Foundation
import PexiovCore

struct UgoiraLoaded: Sendable {
    let metadata: UgoiraMetadata
    let archive: UgoiraArchive
}

/// 动图元数据与压缩包加载（对应原版 `data/UgoiraLoader.kt`）：
/// 优先 app-api（带 token），失败退回网页 ajax；压缩包只从 i.pximg.net 下载并限制大小。
actor UgoiraService {
    static let shared = UgoiraService()

    /// 元数据走 `.pixivAPI`（app-api / 网页），压缩包走 `.pixivImage`，共用全应用节流器。
    private let session: ThrottledSession = {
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

    private static let appUA = AuthCore.appUA
    private static let desktopUA = AuthCore.userAgentsDesktop

    func load(illustId: Int64) async throws -> UgoiraLoaded {
        guard illustId > 0 else { throw UgoiraError.invalid(I18n.t("作品 ID 无效")) }
        let metadata = try await fetchMetadata(illustId: illustId)
        let zipData = try await fetchZip(urlString: metadata.zipUrl)
        let archive = try UgoiraZip.unpack(zipData: zipData, metadata: metadata)
        return UgoiraLoaded(metadata: metadata, archive: archive)
    }

    private func fetchMetadata(illustId: Int64) async throws -> UgoiraMetadata {
        if let token = await AuthManager.shared.accessToken(), !token.isEmpty {
            do {
                let body = try await fetchBody(
                    urlString: "https://app-api.pixiv.net/v1/ugoira/metadata?illust_id=\(illustId)",
                    headers: [
                        "Authorization": "Bearer \(token)",
                        "User-Agent": Self.appUA,
                        "Accept-Language": "zh-CN",
                    ],
                    limit: 512 * 1024
                )
                return try UgoiraMetadata.parse(body)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // 登录态失败时退回网页接口
            }
        }
        let body = try await fetchBody(
            urlString: "https://www.pixiv.net/ajax/illust/\(illustId)/ugoira_meta",
            headers: [
                "User-Agent": Self.desktopUA,
                "Referer": "https://www.pixiv.net/artworks/\(illustId)",
                "Accept-Language": "zh-CN",
            ],
            limit: 512 * 1024
        )
        return try UgoiraMetadata.parse(body)
    }

    private func fetchZip(urlString: String) async throws -> Data {
        guard let url = URL(string: urlString) else {
            throw UgoiraError.invalid(I18n.t("动图压缩包地址无效"))
        }
        var request = URLRequest(url: url)
        request.setValue(Self.desktopUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.pixiv.net/", forHTTPHeaderField: "Referer")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw PixivError.http(code) }
        guard data.count <= UgoiraZip.zipLimit else {
            throw UgoiraError.invalid(I18n.t("动图压缩包过大"))
        }
        return data
    }

    private func fetchBody(urlString: String, headers: [String: String], limit: Int) async throws -> String {
        guard let url = URL(string: urlString) else {
            throw UgoiraError.invalid(I18n.t("地址无效"))
        }
        var request = URLRequest(url: url)
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw PixivError.http(code) }
        guard data.count <= limit else {
            throw UgoiraError.invalid(I18n.t("动图信息过大"))
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw UgoiraError.invalid(I18n.t("动图信息格式错误"))
        }
        return text
    }
}
