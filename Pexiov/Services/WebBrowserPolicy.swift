import Foundation
import UIKit

/// 站内链接与外部浏览器的分流规则。
/// 选中的站内网页统一留在应用内 WKWebView（与网页登录共享 Cookie）；
/// 登录、支付、订阅方案以及其它站点交回系统浏览器。
enum WebBrowserPolicy {
    static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    static func shouldOpenInApp(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        guard isAllowedHost(host) else { return false }
        if isExternalAction(url) { return false }
        return true
    }

    static func isAllowedHost(_ host: String) -> Bool {
        let domains = ["pixiv.net", "fanbox.cc", "booth.pm"]
        return domains.contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    /// 订阅、付款、登录等需要系统浏览器或专门登录页的地址。
    static func isExternalAction(_ url: URL) -> Bool {
        let host = url.host?.lowercased() ?? ""
        let hostLabels = host.split(separator: ".").map(String.init)
        let sensitiveHosts: Set<String> = [
            "checkout", "payment", "accounts", "login", "auth", "pay",
            "downloads", "uploads", "static", "assets",
        ]
        if let firstLabel = hostLabels.first, sensitiveHosts.contains(firstLabel) {
            return true
        }
        let segments = url.path
            .lowercased()
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
        let topLevelActions: Set<String> = [
            "login", "signup", "register", "oauth", "payment", "checkout",
            "subscribe", "subscription", "plans", "plan", "join", "contract",
            "cart", "billing",
        ]
        if let first = segments.first, topLevelActions.contains(first) {
            return true
        }
        // 账号/认证路径下的登录、付款动作；避免误伤 `/tags/plans` 这类内容标签页。
        let nestedAuthPrefixes: Set<String> = ["account", "accounts", "auth", "login", "user", "premium"]
        if segments.count >= 2, segments[1] == "login" || segments[1] == "logout",
           nestedAuthPrefixes.contains(segments[0]) {
            return true
        }
        if segments.count >= 2, nestedAuthPrefixes.contains(segments[0]),
           topLevelActions.contains(segments[1]) {
            return true
        }
        // FANBOX 创作者页的方案/订阅动作（如 `/@creator/plans`）。
        if let first = segments.first, first.hasPrefix("@"),
           segments.count >= 2,
           ["plans", "plan", "contract", "subscribe", "subscription"].contains(segments[1]) {
            return true
        }
        if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
           items.contains(where: { ["redirect", "checkout", "plan"].contains($0.name.lowercased()) }) {
            return true
        }
        return false
    }

    @MainActor
    static func openExternal(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto", "tel"].contains(scheme) else { return }
        UIApplication.shared.open(url)
    }
}
