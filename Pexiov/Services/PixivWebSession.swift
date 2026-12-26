import Combine
import Foundation
import WebKit
import PexiovCore

/// 应用内网页登录态（pixiv 网页 Cookie + CSRF）与网页写接口工具。
/// 对齐上游 `data/PixivWeb.kt` / `WatchlistApi.webCookie`：
/// 评论写操作、云端追更、账号 R-18 同步、「仅显示 R-18」网页过滤都需要这里的 Cookie。
enum PixivWebLoginState: Equatable {
    case none
    case expired
    case mismatch(Int64)
    case ok

    var label: String {
        switch self {
        case .none: return I18n.t("未建立网页登录态")
        case .expired: return I18n.t("网页登录态已过期")
        case .mismatch(let uid): return I18n.f("网页登录的是另一个账号（UID {0}）", String(uid))
        case .ok: return I18n.t("网页登录态正常")
        }
    }

    var isUsable: Bool { self == .ok }
}

struct PixivWebError: LocalizedError {
    let message: String
    let needLogin: Bool

    var errorDescription: String? { message }
}

/// 网页写接口失败分类：401/403 类消息映射登录失效，429 限流，404 作品不存在等。
enum WebFailureMapping {
    nonisolated static func isLoginExpired(_ message: String) -> Bool {
        let msg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = msg.lowercased()
        return msg.contains("再ログイン") || msg.contains("重新登录") || msg.contains("請重新登入")
            || msg.contains("ログインしてください")
            || lower.contains("logged in") || lower.contains("login")
    }

    nonisolated static func generic(
        code: Int,
        message: String,
        rateLimit: String,
        badRequestFallback: String
    ) -> (String, Bool) {
        let msg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if code == 429 { return (rateLimit, false) }
        if code == 401 || isLoginExpired(msg) {
            return (I18n.t("网页登录态过期了，到「我的」重新用网页登录一次喵"), true)
        }
        if code == 404 { return (I18n.t("作品不存在或已被删除喵"), false) }
        if code == 400 || code == 403 {
            return (msg.isEmpty ? badRequestFallback : msg, false)
        }
        return (msg.isEmpty ? I18n.f("操作失败（HTTP {0}）喵", String(code)) : msg, false)
    }
}

/// 网页登录态的 Cookie 持久化：Cookie 原文只进 Keychain，不写日志。
@MainActor
final class PixivWebSession: ObservableObject {
    static let shared = PixivWebSession()

    @Published private(set) var state: PixivWebLoginState = .none
    @Published private(set) var refreshing = false

    struct PersistedCookie: Codable {
        var name: String
        var value: String
        var domain: String
        var path: String
        var expiresAt: Double?
        var isSecure: Bool

        init(
            name: String,
            value: String,
            domain: String,
            path: String,
            expiresAt: Double?,
            isSecure: Bool
        ) {
            self.name = name
            self.value = value
            self.domain = domain
            self.path = path
            self.expiresAt = expiresAt
            self.isSecure = isSecure
        }

        enum CodingKeys: String, CodingKey {
            case name, value, domain, path, expiresAt, isSecure
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            name = try container.decode(String.self, forKey: .name)
            value = try container.decode(String.self, forKey: .value)
            domain = try container.decode(String.self, forKey: .domain)
            path = try container.decode(String.self, forKey: .path)
            expiresAt = try container.decodeIfPresent(Double.self, forKey: .expiresAt)
            // 旧存档没有 isSecure：按非 Secure 兼容，仍可用于 https 请求。
            isSecure = try container.decodeIfPresent(Bool.self, forKey: .isSecure) ?? false
        }
    }

    private let session: ThrottledSession
    /// 测试注入请求桩；生产为 nil，走 `session`（`AppHTTP.webSession`）。
    var loader: ((URLRequest) async throws -> (Data, URLResponse))?
    private var cookies: [PersistedCookie] = []
    private var csrfToken: String?
    private var csrfUid: Int64 = 0
    private var csrfAt = Date.distantPast
    /// 会话世代号：clearCredentials / syncCookies / invalidateAuth 递增，用于丢弃在途旧会话结果。
    private var sessionEpoch: UInt64 = 0

    private static let base = PixivUrls.webBase
    private static let home = PixivUrls.homeWeb
    private static let statusURL = PixivUrls.userSelfStatusWeb
    private static let webUA = AuthCore.userAgentsDesktop
    private static let csrfTTL: TimeInterval = 20 * 60

    /// 默认走共享 `AppHTTP.webSession`；测试可注入打桩 session（不读全局默认会话）。
    init(session: ThrottledSession = AppHTTP.webSession) {
        self.session = session
        loadPersistedCookies()
    }

    // MARK: - Cookie 存取

    /// `pixiv.net` 及其真实子域；`evilpixiv.net` 不算。
    nonisolated static func isPixivDomain(_ domain: String) -> Bool {
        let normalized = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let trimmed = normalized.hasPrefix(".") ? String(normalized.dropFirst()) : normalized
        return trimmed == "pixiv.net" || trimmed.hasSuffix(".pixiv.net")
    }

    private static func normalizedDomain(_ domain: String) -> String {
        let value = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return value.hasPrefix(".") ? String(value.dropFirst()) : value
    }

    private static func cookiePathMatches(cookiePath: String, requestPath: String) -> Bool {
        let cpath = cookiePath.isEmpty ? "/" : cookiePath
        let rpath = requestPath.isEmpty ? "/" : requestPath
        if cpath == "/" || rpath == cpath { return true }
        guard rpath.hasPrefix(cpath) else { return false }
        if cpath.hasSuffix("/") { return true }
        let boundary = rpath.index(rpath.startIndex, offsetBy: cpath.count)
        return boundary < rpath.endIndex && rpath[boundary] == "/"
    }

    /// 按请求 URL 取出可用 Cookie：仅 https + pixiv 域，按 Secure / Domain / Path 过滤，长 path 优先并按 name 去重。
    func cookieHeader(for url: URL) -> String? {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              Self.isPixivDomain(host) else { return nil }
        let now = Date().timeIntervalSince1970
        let requestPath = url.path.isEmpty ? "/" : url.path
        let matching = cookies.filter { cookie in
            guard !cookie.value.isEmpty, Self.isPixivDomain(cookie.domain) else { return false }
            let notExpired = cookie.expiresAt.map { $0 > now } ?? true
            guard notExpired else { return false }
            if cookie.isSecure, url.scheme?.lowercased() != "https" { return false }
            let domain = Self.normalizedDomain(cookie.domain)
            guard host == domain || host.hasSuffix(".\(domain)") else { return false }
            return Self.cookiePathMatches(cookiePath: cookie.path, requestPath: requestPath)
        }.sorted { lhs, rhs in
            if lhs.path.count != rhs.path.count { return lhs.path.count > rhs.path.count }
            return lhs.name < rhs.name
        }
        var seenNames = Set<String>()
        var values: [String] = []
        for cookie in matching where seenNames.insert(cookie.name).inserted {
            values.append("\(cookie.name)=\(cookie.value)")
        }
        guard !values.isEmpty else { return nil }
        return values.joined(separator: "; ")
    }

    var cookieHeader: String? {
        guard let home = URL(string: Self.home) else { return nil }
        return cookieHeader(for: home)
    }

    private func loadPersistedCookies() {
        guard let raw = KeychainStore.string(forKey: PrefsKeys.kcWebCookies),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([PersistedCookie].self, from: data) else {
            cookies = []
            return
        }
        cookies = decoded.filter { Self.isPixivDomain($0.domain) }
    }

    private func persistCookies() {
        guard let data = try? JSONEncoder().encode(cookies),
              let text = String(data: data, encoding: .utf8) else { return }
        if !KeychainStore.set(text, forKey: PrefsKeys.kcWebCookies) {
            AppLog.storage.error("web cookies keychain write failed")
        }
    }

    /// 把 WKWebView 里的 pixiv Cookie 同步到持久 Cookie 罐；用新抓到的集合整体替换旧集合。
    func syncCookies(from webView: WKWebView) async {
        let epoch = beginNewSessionEpoch()
        let store = webView.configuration.websiteDataStore.httpCookieStore
        let all: [HTTPCookie] = await withCheckedContinuation { continuation in
            store.getAllCookies { list in
                continuation.resume(returning: list)
            }
        }
        guard epoch == sessionEpoch else { return }
        let now = Date().timeIntervalSince1970
        var fresh: [String: PersistedCookie] = [:]
        for item in all {
            guard Self.isPixivDomain(item.domain) else { continue }
            if let expires = item.expiresDate?.timeIntervalSince1970, expires <= now { continue }
            let value = PersistedCookie(
                name: item.name,
                value: item.value,
                domain: item.domain,
                path: item.path.isEmpty ? "/" : item.path,
                expiresAt: item.expiresDate?.timeIntervalSince1970,
                isSecure: item.isSecure
            )
            fresh["\(value.domain)|\(value.path)|\(value.name)"] = value
        }
        cookies = Array(fresh.values)
        persistCookies()
        await refreshState()
    }

    /// 直接写入一组 Cookie（用于测试与导入场景）；整体替换并落盘 Keychain。
    func replaceCookies(_ items: [PersistedCookie]) {
        _ = beginNewSessionEpoch()
        cookies = items.filter { Self.isPixivDomain($0.domain) }
        persistCookies()
    }

    /// 立即清理内存 Cookie、Keychain、CSRF 与共享 CookieJar（不发网络请求，不碰 WK 数据仓）。
    func clearCredentials() {
        _ = beginNewSessionEpoch()
        cookies = []
        KeychainStore.delete(PrefsKeys.kcWebCookies)
        state = .none
        for cookie in HTTPCookieStorage.shared.cookies ?? [] where Self.isPixivDomain(cookie.domain) {
            HTTPCookieStorage.shared.deleteCookie(cookie)
        }
    }

    /// 异步清掉默认 WKWebsiteDataStore 的 Cookie 数据仓。
    func clearWebsiteData() async {
        let store = WKWebsiteDataStore.default()
        await withCheckedContinuation { continuation in
            store.removeData(ofTypes: [WKWebsiteDataTypeCookies], modifiedSince: .distantPast) {
                continuation.resume()
            }
        }
    }

    /// 退出登录 / 切换账号时清掉网页 Cookie 与 CSRF 缓存。
    func clear() async {
        clearCredentials()
        await clearWebsiteData()
    }

    /// 只清 CSRF 缓存（登录态 401 重试前调用）：不递增 sessionEpoch，
    /// 避免在途的并发只读请求被误判为「登录状态已更新」而中断。
    func invalidateAuth() {
        clearCSRF()
    }

    private func beginNewSessionEpoch() -> UInt64 {
        sessionEpoch &+= 1
        clearCSRF()
        return sessionEpoch
    }

    private func clearCSRF() {
        csrfToken = nil
        csrfUid = 0
        csrfAt = .distantPast
    }

    // MARK: - 状态检查

    /// 检查网页 Cookie 是否有效、是否与当前 App 登录账号一致。
    /// 只有 401/403 或明确未登录响应才置 expired；断网 / 超时 / 429 / 5xx 不误报过期。
    func refreshState() async {
        let epoch = sessionEpoch
        let appUid = AuthManager.shared.userId
        refreshing = true
        defer {
            if epoch == sessionEpoch { refreshing = false }
        }
        guard let statusURL = URL(string: Self.statusURL), cookieHeader(for: statusURL) != nil else {
            if epoch == sessionEpoch { state = .none }
            return
        }
        do {
            let body = try await getText(Self.statusURL, referer: Self.home, accept: "application/json")
            guard epoch == sessionEpoch, AuthManager.shared.userId == appUid else { return }
            let webUid = Self.parseWebUid(body)
            guard webUid > 0 else {
                state = .expired
                return
            }
            if appUid > 0 && appUid != webUid {
                state = .mismatch(webUid)
            } else {
                state = .ok
            }
        } catch let error as PixivWebError {
            guard epoch == sessionEpoch, AuthManager.shared.userId == appUid else { return }
            if error.needLogin {
                state = .expired
            }
            // 超时 / 限流 / 5xx 等临时错误保留上次状态。
        } catch {
            guard epoch == sessionEpoch, AuthManager.shared.userId == appUid else { return }
            // 网络抖动不把有效 Cookie 误标成过期。
        }
    }

    // MARK: - HTTP

    func getText(
        _ urlString: String,
        referer: String,
        accept: String = "text/html,application/xhtml+xml",
        requireCookie: Bool = true
    ) async throws -> String {
        guard let url = URL(string: urlString),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              Self.isPixivDomain(host) else {
            throw PixivWebError(message: I18n.t("地址无效"), needLogin: false)
        }
        let cookie = cookieHeader(for: url)
        if requireCookie, cookie == nil {
            throw PixivWebError(
                message: I18n.t("要先用应用内网页登录过 pixiv 才能用这个功能喵（我的 → 登录）"),
                needLogin: true
            )
        }
        let epoch = sessionEpoch
        let appUid = AuthManager.shared.userId
        var request = URLRequest(url: url)
        request.httpShouldHandleCookies = false
        request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
        request.setValue(referer, forHTTPHeaderField: "Referer")
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue(LanguageSettings.shared.resolvedLocale.identifier, forHTTPHeaderField: "Accept-Language")
        if let cookie, !cookie.isEmpty {
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        let (data, response) = try await send(request)
        guard epoch == sessionEpoch, AuthManager.shared.userId == appUid else {
            throw PixivWebError(message: I18n.t("登录状态已更新，请重试"), needLogin: false)
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw PixivWebError(message: I18n.f("网页请求失败（HTTP {0}）", String(code)), needLogin: code == 401 || code == 403)
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// 写操作的 CSRF 令牌与网页账号 UID；缓存 20 分钟，失败按需强制刷新。
    private func ensureAuth(force: Bool) async throws -> (token: String, uid: Int64) {
        let epoch = sessionEpoch
        let appUid = AuthManager.shared.userId
        guard AuthManager.shared.isLoggedIn, appUid > 0 else {
            throw PixivWebError(message: I18n.t("先登录 pixiv 账号喵"), needLogin: true)
        }
        guard let homeURL = URL(string: Self.home), cookieHeader(for: homeURL) != nil else {
            throw PixivWebError(
                message: I18n.t("要先用应用内网页登录过 pixiv 才能用这个功能喵（我的 → 登录）"),
                needLogin: true
            )
        }
        if !force, let token = csrfToken, csrfUid == appUid, Date().timeIntervalSince(csrfAt) < Self.csrfTTL {
            return (token, appUid)
        }
        let html: String
        do {
            html = try await getText(Self.home, referer: Self.home)
        } catch let error as PixivWebError {
            throw error
        } catch {
            throw PixivWebError(message: I18n.t("连不上 pixiv 网页版，晚点再试喵"), needLogin: false)
        }
        guard epoch == sessionEpoch, AuthManager.shared.userId == appUid else {
            throw PixivWebError(message: I18n.t("登录状态已更新，请重试"), needLogin: false)
        }
        guard let token = Self.parseCSRFToken(html) else {
            invalidateAuth()
            throw PixivWebError(
                message: I18n.t("网页登录态失效了，到「我的」重新用网页登录一次喵"),
                needLogin: true
            )
        }
        let statusBody: String
        do {
            statusBody = try await getText(Self.statusURL, referer: Self.home, accept: "application/json")
        } catch let error as PixivWebError {
            throw error
        } catch {
            throw PixivWebError(message: I18n.t("连不上 pixiv 网页版，晚点再试喵"), needLogin: false)
        }
        guard epoch == sessionEpoch, AuthManager.shared.userId == appUid else {
            throw PixivWebError(message: I18n.t("登录状态已更新，请重试"), needLogin: false)
        }
        let webUid = Self.parseWebUid(statusBody)
        guard webUid > 0 else {
            invalidateAuth()
            throw PixivWebError(
                message: I18n.t("网页登录态失效了，到「我的」重新用网页登录一次喵"),
                needLogin: true
            )
        }
        guard webUid == appUid else {
            throw PixivWebError(
                message: I18n.f("应用内网页登录的是另一个账号（UID {0}），先把网页登录换回当前账号喵", String(webUid)),
                needLogin: true
            )
        }
        csrfToken = token
        csrfUid = appUid
        csrfAt = Date()
        return (token, appUid)
    }

    func postForm(
        path: String,
        referer: String,
        mapFailure: (Int, String) -> (String, Bool) = PixivWebSession.webFailureMessage,
        fields: @escaping (Int64) -> [String: String]
    ) async throws {
        try await submit(
            path: path,
            referer: referer,
            contentType: "application/x-www-form-urlencoded; charset=utf-8",
            mapFailure: mapFailure
        ) { uid in
            Data(AuthCore.formEncode(fields(uid)).utf8)
        }
    }

    func postJSON(
        path: String,
        referer: String,
        mapFailure: (Int, String) -> (String, Bool) = PixivWebSession.webFailureMessage,
        body: @escaping (Int64) -> String
    ) async throws {
        try await submit(
            path: path,
            referer: referer,
            contentType: "application/json; charset=utf-8",
            mapFailure: mapFailure
        ) { uid in
            Data(body(uid).utf8)
        }
    }

    private func submit(
        path: String,
        referer: String,
        contentType: String,
        mapFailure: (Int, String) -> (String, Bool),
        payload: (Int64) -> Data
    ) async throws {
        guard path.hasPrefix("/"), !path.hasPrefix("//") else {
            throw PixivWebError(message: I18n.t("接口路径无效"), needLogin: false)
        }
        var force = false
        for attempt in 0..<2 {
            let auth = try await ensureAuth(force: force)
            guard let url = URL(string: "\(Self.base)\(path)"),
                  url.scheme?.lowercased() == "https",
                  let host = url.host?.lowercased(),
                  Self.isPixivDomain(host),
                  let cookie = cookieHeader(for: url) else {
                throw PixivWebError(
                    message: I18n.t("要先用应用内网页登录过 pixiv 才能用这个功能喵（我的 → 登录）"),
                    needLogin: true
                )
            }
            let epoch = sessionEpoch
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.httpShouldHandleCookies = false
            request.httpBody = payload(auth.uid)
            request.setValue(Self.webUA, forHTTPHeaderField: "User-Agent")
            request.setValue(referer, forHTTPHeaderField: "Referer")
            request.setValue(Self.base, forHTTPHeaderField: "Origin")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue(LanguageSettings.shared.resolvedLocale.identifier, forHTTPHeaderField: "Accept-Language")
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
            request.setValue(auth.token, forHTTPHeaderField: "x-csrf-token")
            request.setValue(String(auth.uid), forHTTPHeaderField: "x-user-id")
            request.setValue("1", forHTTPHeaderField: "x-pixiv-next")
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")

            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await send(request)
            } catch {
                throw PixivWebError(message: ErrorText.of(error), needLogin: false)
            }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard epoch == sessionEpoch, AuthManager.shared.userId == auth.uid else {
                throw PixivWebError(message: I18n.t("登录状态已更新，请重试"), needLogin: false)
            }
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let errorFlag = Self.boolValue(json?["error"]) ?? false
            if json != nil && !errorFlag && (200..<300).contains(code) {
                return
            }
            if json == nil && (200..<300).contains(code) {
                throw PixivWebError(message: I18n.t("pixiv 返回了看不懂的内容，操作可能没生效喵"), needLogin: false)
            }
            let message = (json?["message"] as? String) ?? ""
            let mapped = mapFailure(code, message)
            if mapped.1 && attempt == 0 {
                invalidateAuth()
                force = true
                continue
            }
            throw PixivWebError(message: mapped.0, needLogin: mapped.1)
        }
    }

    private func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        if let loader { return try await loader(request) }
        return try await session.data(for: request)
    }

    // MARK: - 解析

    nonisolated static func parseWebUid(_ body: String) -> Int64 {
        guard let data = body.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let status = (root["body"] as? [String: Any])?["user_status"] as? [String: Any],
              let raw = status["user_id"] else { return 0 }
        if let text = raw as? String { return Int64(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0 }
        if let number = raw as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return 0 }
            return number.int64Value
        }
        return 0
    }

    nonisolated static func parseCSRFToken(_ html: String) -> String? {
        let patterns = [
            #"\\"api\\":\{\\"token\\":\\"([0-9a-fA-F]{16,64})\\""#,
            #""api":\{"token":"([0-9a-fA-F]{16,64})""#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(html.startIndex..<html.endIndex, in: html)
            if let match = regex.firstMatch(in: html, range: range), match.numberOfRanges > 1,
               let resultRange = Range(match.range(at: 1), in: html) {
                return String(html[resultRange])
            }
        }
        return nil
    }

    nonisolated static func webFailureMessage(code: Int, message: String) -> (String, Bool) {
        let msg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if code == 422, !WebFailureMapping.isLoginExpired(msg) {
            return (I18n.t("设置没同步到账号（请求被拒绝），晚点再试喵"), false)
        }
        return WebFailureMapping.generic(
            code: code,
            message: message,
            rateLimit: I18n.t("操作太频繁了，歇一会儿再试喵"),
            badRequestFallback: I18n.f("操作没成功（HTTP {0}），可能被限制了喵", String(code))
        )
    }

    nonisolated private static func boolValue(_ raw: Any?) -> Bool? {
        if let value = raw as? Bool { return value }
        if let value = raw as? NSNumber { return value.boolValue }
        if let value = raw as? String { return value == "true" || value == "1" }
        return nil
    }
}
