import Foundation

/// GitHub 发布页解析（对应原版 `data/ReleasePage.kt`）：
/// `/releases/latest` 的跳转只用来确定正式版 tag；发布说明优先读 `/releases/tag/{tag}` 页面，
/// 页面信息不足时由 `UpdateChecker` 回退到 GitHub API。
public enum ReleasePage {
    public static let releasesBase = "https://github.com/Akina114/Pexiov-iOS/releases"
    public static let latest = "\(releasesBase)/latest"
    private static let tagPrefix = "\(releasesBase)/tag/"

    private static let stable = try! NSRegularExpression(pattern: "^[vV]?[0-9]{1,9}(?:\\.[0-9]{1,9}){1,3}$")

    /// 正式版 tag：`v1.6.107` / `1.6.107`（1–4 段数字）。
    public static func isStable(_ tag: String) -> Bool {
        let ns = tag as NSString
        return stable.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)) != nil
    }

    /// 从 `/releases/latest` 的跳转地址（响应头 Location 或跟随跳转后的最终 URL）取出 tag。
    /// 不是发布 tag 地址或不是正式版时返回 nil。
    public static func tag(from location: String?) -> String? {
        guard let location, !location.isEmpty else { return nil }
        let absolute: String
        if location.hasPrefix("/") {
            absolute = "https://github.com" + location
        } else {
            absolute = location
        }
        guard absolute.hasPrefix(tagPrefix) else { return nil }
        let rest = absolute.dropFirst(tagPrefix.count)
        let tag = rest.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return isStable(tag) ? tag : nil
    }

    /// 从 `/releases/tag/{tag}` 页面提取发布说明：定位 `data-test-selector="body-content"` 块并去 HTML。
    /// 页面版式不符或内容过大时返回空串。
    public static func parseNotes(_ html: String) -> String {
        let marker = "data-test-selector=\"body-content\""
        guard let markerRange = html.range(of: marker),
              let from = html.range(of: ">", range: markerRange.upperBound..<html.endIndex),
              let end = html.range(of: "</div>", range: from.upperBound..<html.endIndex),
              html.distance(from: from.upperBound, to: end.lowerBound) <= 128 * 1024 else {
            return ""
        }
        var text = String(html[from.upperBound..<end.lowerBound])
        text = text.replacingOccurrences(of: "<li>", with: "• ")
        text = text.replacingOccurrences(
            of: "(?i)</(?:p|li|h[1-6]|pre)>|<br\\s*/?>",
            with: "\n",
            options: .regularExpression
        )
        text = text.replacingOccurrences(of: "<[^>]{1,2048}>", with: "", options: .regularExpression)
        text = text
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
        text = text.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
