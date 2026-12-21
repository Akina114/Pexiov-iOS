import Foundation
import PexiovCore

/// GitHub 更新检查（对应原版「检查更新」）：
/// 优先读 GitHub 发布页（`/releases/latest` 跳转取 tag → `/releases/tag/{tag}` 取发布说明），
/// 页面信息不足或请求失败时再回退到 GitHub API；都只读公开信息，不携带 pixiv 登录态。
enum UpdateChecker {
    struct Release: Sendable {
        let tag: String
        let version: String
        let url: String
        let notes: String
    }

    private static let repoBase = "https://github.com/Akina114/Pexiov-iOS"
    private static let latestPageURL = URL(string: ReleasePage.latest)!
    private static let apiURL = URL(string: "https://api.github.com/repos/Akina114/Pexiov-iOS/releases/latest")!

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    /// 返回比当前版本更新的正式版；已是最新返回 nil；网络/解析失败抛错。
    static func latest(currentVersion: String = AppInfo.version) async throws -> Release? {
        if let tag = await webLatestTag() {
            let version = stripPrefix(tag)
            guard isNewer(version, than: currentVersion) else { return nil }
            let pageURL = "\(repoBase)/releases/tag/\(tag)"
            let webNotes = await webReleaseNotes(tag: tag)
            if !webNotes.isEmpty {
                return Release(tag: tag, version: version, url: pageURL, notes: webNotes)
            }
            // 页面说明没解析出来（或发布页版式变化）：回退 API；API 失败时仍保留已确认的版本与发布页。
            if let api = try? await apiLatest(currentVersion: currentVersion) {
                return api
            }
            return Release(tag: tag, version: version, url: pageURL, notes: webNotes)
        }
        return try await apiLatest(currentVersion: currentVersion)
    }

    /// 网页 `/releases/latest` 跟随跳转后的最终地址 → tag；网络错误 / 非正式版 / 无发布返回 nil。
    private static func webLatestTag() async -> String? {
        var request = URLRequest(url: latestPageURL)
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        request.setValue("Pexiov-iOS", forHTTPHeaderField: "User-Agent")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        guard let (_, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else { return nil }
        return ReleasePage.tag(from: response.url?.absoluteString)
    }

    /// 发布页正文（`/releases/tag/{tag}`）提取说明；失败返回空串。
    private static func webReleaseNotes(tag: String) async -> String {
        guard let url = URL(string: "\(repoBase)/releases/tag/\(tag)") else { return "" }
        var request = URLRequest(url: url)
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        request.setValue("Pexiov-iOS", forHTTPHeaderField: "User-Agent")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              data.count <= 2 * 1024 * 1024,
              let html = String(data: data, encoding: .utf8) else { return "" }
        return ReleasePage.parseNotes(html)
    }

    /// GitHub API 兜底：读取正式发布记录；网络/解析失败抛错。
    private static func apiLatest(currentVersion: String) async throws -> Release? {
        var request = URLRequest(url: apiURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Pexiov-iOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw PixivError.message("HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PixivError.message(I18n.t("响应格式异常"))
        }
        let tag = (json["tag_name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty, ReleasePage.isStable(tag) else { return nil }
        if json["draft"] as? Bool == true || json["prerelease"] as? Bool == true {
            return nil
        }
        let version = stripPrefix(tag)
        guard isNewer(version, than: currentVersion) else { return nil }
        return Release(
            tag: tag,
            version: version,
            url: json["html_url"] as? String ?? "\(repoBase)/releases/tag/\(tag)",
            notes: json["body"] as? String ?? ""
        )
    }

    private static func stripPrefix(_ tag: String) -> String {
        tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
    }

    /// 逐段数字比较版本号（1.6.107 > 1.5.8）；无法解析的段落按 0 处理。
    static func isNewer(_ remote: String, than local: String) -> Bool {
        let r = remote.split(separator: ".").map { Int($0) ?? 0 }
        let l = local.split(separator: ".").map { Int($0) ?? 0 }
        let count = max(r.count, l.count)
        for i in 0..<count {
            let a = i < r.count ? r[i] : 0
            let b = i < l.count ? l[i] : 0
            if a != b { return a > b }
        }
        return false
    }
}
