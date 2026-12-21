import Foundation
import PexiovCore

/// GitHub Release 更新检查（对应原版「检查更新」）：读取 iOS 移植仓库最新正式版并比较版本号。
enum UpdateChecker {
    struct Release: Sendable {
        let tag: String
        let version: String
        let url: String
        let notes: String
    }

    private static let latestURL = URL(string: "https://api.github.com/repos/Akina114/Pexiov-iOS/releases/latest")!

    /// 返回比当前版本更新的正式版；已是最新返回 nil；网络/解析失败抛错。
    static func latest(currentVersion: String = AppInfo.version) async throws -> Release? {
        var request = URLRequest(url: latestURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Pexiov-iOS", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw PixivError.message("HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PixivError.message(I18n.t("响应格式异常"))
        }
        let tag = (json["tag_name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty else { return nil }
        if json["draft"] as? Bool == true || json["prerelease"] as? Bool == true {
            return nil
        }
        let version = tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
        guard isNewer(version, than: currentVersion) else { return nil }
        return Release(
            tag: tag,
            version: version,
            url: json["html_url"] as? String ?? "",
            notes: json["body"] as? String ?? ""
        )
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
