import XCTest
import PexiovCore
@testable import Pexiov

// MARK: - 测试同步原语（不依赖真实网络）

private final class LockedBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ value: T) { self.value = value }
    func get() -> T {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
    func set(_ newValue: T) {
        lock.lock()
        defer { lock.unlock() }
        value = newValue
    }
    @discardableResult
    func update<R: Sendable>(_ body: (inout T) -> R) -> R {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}

private final class AsyncLatch: @unchecked Sendable {
    private let lock = NSLock()
    private var signaled = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func signal() {
        lock.lock()
        signaled = true
        let current = waiters
        waiters.removeAll()
        lock.unlock()
        current.forEach { $0.resume() }
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if signaled {
                lock.unlock()
                continuation.resume()
            } else {
                waiters.append(continuation)
                lock.unlock()
            }
        }
    }
}

private final class ContinuationSlot<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value?
    private var waiters: [CheckedContinuation<Value, Never>] = []

    func resume(with value: Value) {
        lock.lock()
        if !waiters.isEmpty {
            let first = waiters.removeFirst()
            lock.unlock()
            first.resume(returning: value)
        } else {
            stored = value
            lock.unlock()
        }
    }

    func wait() async -> Value {
        await withCheckedContinuation { continuation in
            lock.lock()
            if let stored {
                self.stored = nil
                lock.unlock()
                continuation.resume(returning: stored)
            } else {
                waiters.append(continuation)
                lock.unlock()
            }
        }
    }
}

private func makeResponse(_ request: URLRequest, status: Int) -> HTTPURLResponse {
    HTTPURLResponse(
        url: request.url ?? URL(string: "https://www.pixiv.net/")!,
        statusCode: status,
        httpVersion: "HTTP/1.1",
        headerFields: nil
    )!
}

private func makeToken(access: String, refresh: String, userId: Int64, name: String = "tester") -> AuthToken {
    AuthToken(
        accessToken: access,
        refreshToken: refresh,
        expiresIn: 3600,
        userName: name,
        userId: userId,
        isPremium: false
    )
}

private struct AuthStateBackup {
    let keychain: [String: String]
    let savedDefaults: [String: Any]
    let cookies: [HTTPCookie]

    private static let keychainKeys = [
        PrefsKeys.kcAccessToken, PrefsKeys.kcRefreshToken, PrefsKeys.kcExpiresAt,
        PrefsKeys.kcAccountEmail, PrefsKeys.kcWebCookies,
    ]
    private static let defaultsKeys = [
        PrefsKeys.userName, PrefsKeys.userId, PrefsKeys.isPremium, PrefsKeys.accountHandle,
        PrefsKeys.accountVerified, PrefsKeys.accountRating, PrefsKeys.accountLoginMethod,
        PrefsKeys.userAvatar,
    ]

    @MainActor
    static func capture() -> AuthStateBackup {
        var kc: [String: String] = [:]
        for key in keychainKeys {
            if let value = KeychainStore.string(forKey: key) { kc[key] = value }
        }
        let defaults = UserDefaults.standard
        var d: [String: Any] = [:]
        for key in defaultsKeys {
            if let value = defaults.object(forKey: key) { d[key] = value }
        }
        let cookies = (HTTPCookieStorage.shared.cookies ?? []).filter {
            PixivWebSession.isPixivDomain($0.domain)
        }
        return AuthStateBackup(keychain: kc, savedDefaults: d, cookies: cookies)
    }

    @MainActor
    func restore() {
        AuthManager.shared.tokenPoster = nil
        AuthManager.shared.logout()
        PixivWebSession.shared.clearCredentials()

        for key in Self.keychainKeys where keychain[key] == nil {
            KeychainStore.delete(key)
        }
        for (key, value) in keychain {
            KeychainStore.set(value, forKey: key)
        }
        let defaults = UserDefaults.standard
        for key in Self.defaultsKeys where savedDefaults[key] == nil {
            defaults.removeObject(forKey: key)
        }
        for (key, value) in savedDefaults {
            defaults.set(value, forKey: key)
        }
        let current = (HTTPCookieStorage.shared.cookies ?? []).filter {
            PixivWebSession.isPixivDomain($0.domain)
        }
        for cookie in current { HTTPCookieStorage.shared.deleteCookie(cookie) }
        for cookie in cookies { HTTPCookieStorage.shared.setCookie(cookie) }

        // 只重新加载内存状态，不重新走登录流程，避免覆盖原 expiresAt / 账号邮箱 / 网页 Cookie。
        AuthManager.shared.reloadPersistedState()
    }
}

private extension Result {
    var isSuccessOrNil: Bool {
        switch self {
        case .success: return true
        case .failure: return false
        }
    }
}

@MainActor
private func withCleanAuthState<T>(_ body: () async throws -> T) async throws -> T {
    let backup = AuthStateBackup.capture()
    AuthManager.shared.tokenPoster = nil
    AuthManager.shared.logout()
    PixivWebSession.shared.clearCredentials()
    do {
        let result = try await body()
        backup.restore()
        return result
    } catch {
        backup.restore()
        throw error
    }
}

@MainActor
private func waitUntil(_ timeout: TimeInterval = 2, _ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return condition()
}

@MainActor
private func loginSharedAccount(_ uid: Int64) async {
    AuthManager.shared.tokenPoster = { _ in
        makeToken(access: "at-web", refresh: "rt-web", userId: uid)
    }
    _ = await AuthManager.shared.loginWithRefreshToken("rt-web-seed")
    AuthManager.shared.tokenPoster = nil
}

// MARK: - AuthManager

@MainActor
final class AuthManagerStateTests: XCTestCase {

    func testAuthStateBackupRestorePreservesKeychainExpiryAndCookies() async throws {
        try await withCleanAuthState {
            let expires = Int64(Date().timeIntervalSince1970 * 1000) - 60_000
            KeychainStore.set("at-orig", forKey: PrefsKeys.kcAccessToken)
            KeychainStore.set("rt-orig", forKey: PrefsKeys.kcRefreshToken)
            KeychainStore.set(expires, forKey: PrefsKeys.kcExpiresAt)
            KeychainStore.set("mail@example.com", forKey: PrefsKeys.kcAccountEmail)
            KeychainStore.set("web-cookie", forKey: PrefsKeys.kcWebCookies)
            UserDefaults.standard.set("orig-user", forKey: PrefsKeys.userName)
            UserDefaults.standard.set("101", forKey: PrefsKeys.userId)

            let backup = AuthStateBackup.capture()
            KeychainStore.set("at-mut", forKey: PrefsKeys.kcAccessToken)
            KeychainStore.set(Int64(Date().timeIntervalSince1970 * 1000) + 3_600_000, forKey: PrefsKeys.kcExpiresAt)
            KeychainStore.delete(PrefsKeys.kcAccountEmail)
            KeychainStore.delete(PrefsKeys.kcWebCookies)
            backup.restore()

            XCTAssertEqual(KeychainStore.string(forKey: PrefsKeys.kcAccessToken), "at-orig")
            XCTAssertEqual(KeychainStore.string(forKey: PrefsKeys.kcRefreshToken), "rt-orig")
            XCTAssertEqual(KeychainStore.int64(forKey: PrefsKeys.kcExpiresAt), expires)
            XCTAssertEqual(KeychainStore.string(forKey: PrefsKeys.kcAccountEmail), "mail@example.com")
            XCTAssertEqual(KeychainStore.string(forKey: PrefsKeys.kcWebCookies), "web-cookie")
            XCTAssertTrue(AuthManager.shared.isLoggedIn)
            XCTAssertEqual(AuthManager.shared.userName, "orig-user")
            XCTAssertEqual(AuthManager.shared.userId, 101)
        }
    }

    func testLogoutDuringInFlightRefreshThenNewLoginSurvives() async throws {
        try await withCleanAuthState {
            let posterStarted = AsyncLatch()
            let slot = ContinuationSlot<AuthToken>()
            let auth = AuthManager(tokenPoster: { _ in
                posterStarted.signal()
                return await slot.wait()
            })

            KeychainStore.set("old-rt", forKey: PrefsKeys.kcRefreshToken)
            KeychainStore.set("old-at", forKey: PrefsKeys.kcAccessToken)
            KeychainStore.set(Int64(Date().timeIntervalSince1970 * 1000) - 10_000, forKey: PrefsKeys.kcExpiresAt)

            let refreshTask = Task { await auth.accessToken() }
            await posterStarted.wait()
            auth.logout()

            // 先登录新账号 C，随后旧续期响应才到达：不得覆盖新账号。
            auth.tokenPoster = { _ in makeToken(access: "at-c", refresh: "rt-c", userId: 303, name: "c") }
            let loginResult = await auth.loginWithRefreshToken("rt-c")
            XCTAssertTrue(loginResult.isSuccessOrNil)

            slot.resume(with: makeToken(access: "at-stale", refresh: "rt-rotated", userId: 101))
            _ = await refreshTask.value

            XCTAssertTrue(auth.isLoggedIn)
            XCTAssertEqual(auth.userId, 303)
            XCTAssertEqual(KeychainStore.string(forKey: PrefsKeys.kcRefreshToken), "rt-c")
            XCTAssertEqual(KeychainStore.string(forKey: PrefsKeys.kcAccessToken), "at-c")
        }
    }

    func testLogoutWithNoSubsequentLoginStaysLoggedOut() async throws {
        try await withCleanAuthState {
            let posterStarted = AsyncLatch()
            let slot = ContinuationSlot<AuthToken>()
            let auth = AuthManager(tokenPoster: { _ in
                posterStarted.signal()
                return await slot.wait()
            })
            KeychainStore.set("rt-1", forKey: PrefsKeys.kcRefreshToken)
            KeychainStore.set("at-1", forKey: PrefsKeys.kcAccessToken)
            KeychainStore.set(Int64(Date().timeIntervalSince1970 * 1000) - 10_000, forKey: PrefsKeys.kcExpiresAt)

            let task = Task { await auth.accessToken() }
            await posterStarted.wait()
            auth.logout()
            slot.resume(with: makeToken(access: "at-late", refresh: "rt-late", userId: 101))

            let result = await task.value
            XCTAssertNil(result)
            XCTAssertFalse(auth.isLoggedIn)
            XCTAssertNil(KeychainStore.string(forKey: PrefsKeys.kcRefreshToken))
        }
    }

    func testConcurrentRefreshRequestsShareSingleFlightTask() async throws {
        try await withCleanAuthState {
            let refreshCalls = LockedBox(0)
            let auth = AuthManager(tokenPoster: { _ in
                refreshCalls.update { $0 += 1; return $0 }
                return makeToken(access: "at-new", refresh: "rt-new", userId: 101)
            })
            let login = await auth.loginWithRefreshToken("rt-init")
            XCTAssertTrue(login.isSuccessOrNil)
            KeychainStore.set(Int64(Date().timeIntervalSince1970 * 1000) - 10_000, forKey: PrefsKeys.kcExpiresAt)

            async let t1 = auth.accessToken()
            async let t2 = auth.accessToken()
            async let t3 = auth.refreshAccount()
            let (a, b, c) = await (t1, t2, t3)

            XCTAssertEqual(a, "at-new")
            XCTAssertEqual(b, "at-new")
            XCTAssertTrue(c.isSuccessOrNil)
            XCTAssertEqual(refreshCalls.get(), 2, "1 次登录 + 1 次合并续期，不应重复轮换 refresh_token")
            XCTAssertEqual(KeychainStore.string(forKey: PrefsKeys.kcRefreshToken), "rt-new")
        }
    }

    func testInvalidGrantOnRefreshClearsLogin() async throws {
        try await withCleanAuthState {
            let auth = AuthManager(tokenPoster: { form in
                if form["grant_type"] == "refresh_token" && form["refresh_token"] == "rt-revoked" {
                    throw PixivError.message("invalid_grant")
                }
                return makeToken(access: "at-ok", refresh: "rt-ok", userId: 101)
            })
            let seeded = await auth.loginWithRefreshToken("rt-seed")
            XCTAssertTrue(seeded.isSuccessOrNil)
            KeychainStore.set("rt-revoked", forKey: PrefsKeys.kcRefreshToken)
            KeychainStore.set(Int64(Date().timeIntervalSince1970 * 1000) - 10_000, forKey: PrefsKeys.kcExpiresAt)

            let token = await auth.accessToken()
            XCTAssertNil(token)
            XCTAssertFalse(auth.isLoggedIn)
            XCTAssertNil(KeychainStore.string(forKey: PrefsKeys.kcRefreshToken))
        }
    }

    func testExchangeCodeAfterNewerLoginIsDiscarded() async throws {
        try await withCleanAuthState {
            let codeGate = AsyncLatch()
            let codeSlot = ContinuationSlot<AuthToken>()
            let auth = AuthManager(tokenPoster: { form in
                if form["grant_type"] == "authorization_code" {
                    codeGate.signal()
                    return await codeSlot.wait()
                }
                return makeToken(access: "at-other", refresh: "rt-other", userId: 202)
            })
            _ = auth.buildLoginUrl()
            let exchange = Task { await auth.exchangeCode("code-1") }
            await codeGate.wait()

            let newer = await auth.loginWithRefreshToken("rt-2")
            XCTAssertTrue(newer.isSuccessOrNil)

            codeSlot.resume(with: makeToken(access: "at-old", refresh: "rt-old", userId: 101))
            let result = await exchange.value
            XCTAssertFalse(result.isSuccessOrNil)
            XCTAssertEqual(auth.userId, 202)
            XCTAssertEqual(KeychainStore.string(forKey: PrefsKeys.kcRefreshToken), "rt-other")
        }
    }
}

// MARK: - PixivWebSession

@MainActor
final class PixivWebSessionStateTests: XCTestCase {

    private func makeCookie(
        _ name: String,
        value: String,
        domain: String = ".pixiv.net",
        path: String = "/",
        expiresAt: Double? = nil,
        isSecure: Bool = true
    ) -> PixivWebSession.PersistedCookie {
        PixivWebSession.PersistedCookie(
            name: name,
            value: value,
            domain: domain,
            path: path,
            expiresAt: expiresAt ?? (Date().timeIntervalSince1970 + 3600),
            isSecure: isSecure
        )
    }

    func testCookieHeaderFiltersDomainPathExpiryAndDeduplicates() async throws {
        try await withCleanAuthState {
            let web = PixivWebSession()
            web.replaceCookies([
                makeCookie("sid", value: "root-value", path: "/"),
                makeCookie("sid", value: "touch-value", path: "/touch"),
                makeCookie("expired", value: "gone", expiresAt: Date().timeIntervalSince1970 - 60),
                makeCookie("subOnly", value: "touch", domain: "touch.pixiv.net"),
                makeCookie("evil", value: "bad", domain: "evilpixiv.net"),
                makeCookie("empty", value: ""),
            ])

            let touch = web.cookieHeader(for: URL(string: "https://www.pixiv.net/touch/ajax/user/self/status")!) ?? ""
            XCTAssertTrue(touch.contains("sid=touch-value"), "长 path 同名 cookie 优先")
            XCTAssertFalse(touch.contains("root-value"), "同名 cookie 去重后不应再带根路径值")
            XCTAssertFalse(touch.contains("expired"))
            XCTAssertFalse(touch.contains("subOnly"))
            XCTAssertFalse(touch.contains("evil"))

            let root = web.cookieHeader(for: URL(string: "https://www.pixiv.net/artworks/1")!) ?? ""
            XCTAssertTrue(root.contains("sid=root-value"))
            XCTAssertFalse(root.contains("touch-value"))

            let touchHost = web.cookieHeader(for: URL(string: "https://touch.pixiv.net/")!) ?? ""
            XCTAssertTrue(touchHost.contains("subOnly=touch"))

            XCTAssertNil(web.cookieHeader(for: URL(string: "http://www.pixiv.net/")!))
            XCTAssertNil(web.cookieHeader(for: URL(string: "https://evilpixiv.net/")!))

            // 整体替换而非合并，并落盘 Keychain 供新实例恢复。
            web.replaceCookies([makeCookie("fresh", value: "only")])
            let reloaded = PixivWebSession()
            XCTAssertEqual(reloaded.cookieHeader, "fresh=only")
        }
    }

    func testGetTextRejectsUnsafeTargetsAndPostFormRejectsBadPaths() async throws {
        try await withCleanAuthState {
            let web = PixivWebSession()
            web.replaceCookies([makeCookie("sid", value: "secret")])
            let requestCount = LockedBox(0)
            web.loader = { request in
                requestCount.update { $0 += 1; return $0 }
                return (Data("{}".utf8), makeResponse(request, status: 200))
            }

            for badURL in ["http://www.pixiv.net/ajax/x", "https://evilpixiv.net/x", "https://pixiv.net.evil.com/x"] {
                do {
                    _ = try await web.getText(badURL, referer: "https://www.pixiv.net/")
                    XCTFail("应拒绝 \(badURL)")
                } catch let error as PixivWebError {
                    XCTAssertFalse(error.needLogin)
                }
            }
            for badPath in ["//evil.com/rpc", "rpc/post_comment.php", ""] {
                do {
                    try await web.postForm(path: badPath, referer: "https://www.pixiv.net/") { _ in [:] }
                    XCTFail("应拒绝路径 \(badPath)")
                } catch let error as PixivWebError {
                    XCTAssertFalse(error.needLogin)
                }
            }
            XCTAssertEqual(requestCount.get(), 0, "非法目标不应发出任何网络请求")
        }
    }

    func testRefreshStateDistinguishesExpiredFromTemporaryErrors() async throws {
        try await withCleanAuthState {
            await loginSharedAccount(12345)
            let web = PixivWebSession()
            web.replaceCookies([makeCookie("sid", value: "valid")])

            let statusMode = LockedBox(0)
            web.loader = { request in
                let status: Int
                let body: String
                switch statusMode.get() {
                case 1: status = 429; body = "{}"
                case 2: status = 500; body = "{}"
                default: status = 200; body = #"{"body":{"user_status":{"user_id":"12345"}}}"#
                }
                return (Data(body.utf8), makeResponse(request, status: status))
            }

            await web.refreshState()
            XCTAssertEqual(web.state, .ok)

            statusMode.set(1)
            await web.refreshState()
            XCTAssertEqual(web.state, .ok, "429 限流不应误标登录过期")

            statusMode.set(2)
            await web.refreshState()
            XCTAssertEqual(web.state, .ok, "5xx 不应误标登录过期")

            web.loader = { _ in throw URLError(.notConnectedToInternet) }
            await web.refreshState()
            XCTAssertEqual(web.state, .ok, "断网不应误标登录过期")

            web.loader = { request in
                (Data(#"{"body":{"user_status":{"user_id":"999"}}}"#.utf8), makeResponse(request, status: 200))
            }
            await web.refreshState()
            XCTAssertEqual(web.state, .mismatch(999))

            web.loader = { request in
                (Data("{}".utf8), makeResponse(request, status: 401))
            }
            await web.refreshState()
            XCTAssertEqual(web.state, .expired, "401 即使无 message 也应判定网页登录态过期")

            web.loader = { request in
                (Data(#"{"body":{"user_status":{"user_id":0}}}"#.utf8), makeResponse(request, status: 200))
            }
            await web.refreshState()
            XCTAssertEqual(web.state, .expired)
        }
    }

    func testSubmitRetriesOnceOn401AndConcurrentSlowReadSurvivesCSRFReset() async throws {
        try await withCleanAuthState {
            await loginSharedAccount(12345)
            let web = PixivWebSession()
            web.replaceCookies([makeCookie("sid", value: "cookie")])

            let csrfGeneration = LockedBox(0)
            let postTokens = LockedBox<[String]>([])
            let slowReadStarted = AsyncLatch()
            let slowReadRelease = AsyncLatch()

            web.loader = { request in
                let path = request.url?.path ?? ""
                if path == "/" {
                    let gen = csrfGeneration.update { $0 += 1; return $0 }
                    let token = gen == 1 ? "aaaa1111bbbb2222" : "cccc3333dddd4444"
                    let html = #""api":{"token":"\#(token)"}"#
                    return (Data(html.utf8), makeResponse(request, status: 200))
                }
                if path == "/touch/ajax/user/self/status" {
                    return (Data(#"{"body":{"user_status":{"user_id":"12345"}}}"#.utf8), makeResponse(request, status: 200))
                }
                if path == "/slow" {
                    slowReadStarted.signal()
                    await slowReadRelease.wait()
                    return (Data("slow-ok".utf8), makeResponse(request, status: 200))
                }
                if path == "/rpc/post_comment.php" {
                    let csrf = request.value(forHTTPHeaderField: "x-csrf-token") ?? ""
                    postTokens.update { $0.append(csrf) }
                    if postTokens.get().count == 1 {
                        return (Data(#"{"error":true,"message":""}"#.utf8), makeResponse(request, status: 401))
                    }
                    return (Data(#"{"error":false,"body":{}}"#.utf8), makeResponse(request, status: 200))
                }
                return (Data("{}".utf8), makeResponse(request, status: 404))
            }

            async let slowResult: String = web.getText(
                "https://www.pixiv.net/slow",
                referer: "https://www.pixiv.net/"
            )
            await slowReadStarted.wait()

            // 直接调用 invalidateAuth 也不能打断上面的在途慢读。
            web.invalidateAuth()
            try await web.postForm(
                path: "/rpc/post_comment.php",
                referer: "https://www.pixiv.net/",
                fields: { uid in ["uid": String(uid), "comment": "hi"] }
            )
            slowReadRelease.signal()
            let slowText = try await slowResult

            XCTAssertEqual(slowText, "slow-ok")
            XCTAssertEqual(postTokens.get(), ["aaaa1111bbbb2222", "cccc3333dddd4444"], "401 后应强制刷新 CSRF 并重试恰好一次")
            XCTAssertEqual(csrfGeneration.get(), 2, "CSRF 请求一次拿原始 token，401 强刷后重试；invalidateAuth 只让下次写重新拉取一次")
        }
    }

    func testSubmitStopsAfterSecondAuthFailureAndRejectsHTML200() async throws {
        try await withCleanAuthState {
            await loginSharedAccount(12345)
            let web = PixivWebSession()
            web.replaceCookies([makeCookie("sid", value: "cookie")])

            let mode = LockedBox(0) // 0 = persistent 401 JSON; 1 = 200 HTML challenge
            let postCount = LockedBox(0)

            web.loader = { request in
                let path = request.url?.path ?? ""
                if path == "/" {
                    return (Data(#""api":{"token":"aaaa1111bbbb2222"}"#.utf8), makeResponse(request, status: 200))
                }
                if path == "/touch/ajax/user/self/status" {
                    return (Data(#"{"body":{"user_status":{"user_id":"12345"}}}"#.utf8), makeResponse(request, status: 200))
                }
                postCount.update { $0 += 1 }
                if mode.get() == 0 {
                    return (Data(#"{"error":true,"message":""}"#.utf8), makeResponse(request, status: 401))
                }
                return (Data("<html>challenge</html>".utf8), makeResponse(request, status: 200))
            }

            do {
                try await web.postForm(path: "/rpc/post_comment.php", referer: "https://www.pixiv.net/") { _ in [:] }
                XCTFail("持续 401 必须抛错")
            } catch let error as PixivWebError {
                XCTAssertTrue(error.needLogin)
            }
            XCTAssertEqual(postCount.get(), 2, "写接口最多尝试 2 次，不得死循环")

            mode.set(1)
            postCount.set(0)
            do {
                try await web.postForm(path: "/rpc/post_comment.php", referer: "https://www.pixiv.net/") { _ in [:] }
                XCTFail("200 返回非 JSON 不能当成功")
            } catch let error as PixivWebError {
                XCTAssertFalse(error.needLogin)
            }
            XCTAssertEqual(postCount.get(), 1, "非 JSON 200 不应盲目重试写操作")
        }
    }
}

// MARK: - FavoritesStore

@MainActor
final class FavoritesStoreStateTests: XCTestCase {

    private func makeStore(suiteName: String, directory: URL) -> FavoritesStore {
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return FavoritesStore(
            defaults: defaults,
            snapshotStore: FavoritesSnapshotStore(directory: directory)
        )
    }

    private func cleanTempStore(suite: String, dir: URL) {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: dir)
    }

    private func work(_ id: Int64) -> Illust {
        Illust(
            rank: 0,
            id: id,
            title: "作品\(id)",
            userName: "作者",
            userId: 1,
            tags: [],
            width: 800,
            height: 600,
            viewCount: 0,
            thumbUrl: ""
        )
    }

    func testAddSyncFailureKeepsLocalStarAndRetrySucceeds() async throws {
        try await withCleanAuthState {
            await loginSharedAccount(101)
            let suite = "FavTests.\(UUID().uuidString)"
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("FavTests-\(UUID().uuidString)")
            defer { cleanTempStore(suite: suite, dir: dir) }
            let store = makeStore(suiteName: suite, directory: dir)
            let shouldFail = LockedBox(true)
            let targets = LockedBox<[String]>([])

            store.bookmarkDetailHandler = { _, _ in BookmarkDetail(saved: nil, suggestions: []) }
            store.bookmarkChangeHandler = { _, id, _, target in
                targets.update { $0.append("\(id):\(target?.visibility.rawValue ?? "none")") }
                if shouldFail.get() { throw PixivError.message("network down") }
            }

            store.toggle(work(555))
            XCTAssertTrue(store.contains(555), "加收藏必须先立即写本地")
            let settled = await waitUntil { !store.syncing(555) }
            XCTAssertTrue(settled)
            XCTAssertTrue(store.contains(555), "同步失败不能撤销本地星标")
            XCTAssertTrue(store.needsRetry(555))

            shouldFail.set(false)
            store.retry(owner: 101, id: 555)
            let retried = await waitUntil { !store.syncing(555) }
            XCTAssertTrue(retried)
            XCTAssertFalse(store.needsRetry(555))
            XCTAssertTrue(store.contains(555))
            XCTAssertEqual(targets.get(), ["555:private", "555:private"], "默认新收藏按本地方案同步为私密收藏")
        }
    }

    func testRemoveSyncFailureRetainsLocalStar() async throws {
        try await withCleanAuthState {
            await loginSharedAccount(101)
            let suite = "FavTests.\(UUID().uuidString)"
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("FavTests-\(UUID().uuidString)")
            defer { cleanTempStore(suite: suite, dir: dir) }
            let store = makeStore(suiteName: suite, directory: dir)
            let shouldFail = LockedBox(false)

            store.bookmarkDetailHandler = { _, _ in
                BookmarkDetail(saved: BookmarkSelection(visibility: .private), suggestions: [])
            }
            store.bookmarkChangeHandler = { _, _, _, _ in
                if shouldFail.get() { throw PixivError.http(500) }
            }

            store.toggle(work(777))
            let added = await waitUntil { !store.syncing(777) }
            XCTAssertTrue(added)
            XCTAssertTrue(store.contains(777))

            shouldFail.set(true)
            store.toggle(work(777))
            let removed = await waitUntil { !store.syncing(777) }
            XCTAssertTrue(removed)
            XCTAssertTrue(store.contains(777), "取消收藏失败时本地星标必须保留")
        }
    }

    func testStaleTaskFromPreviousAccountDoesNotClearNewTaskTracking() async throws {
        try await withCleanAuthState {
            await loginSharedAccount(101)
            let suite = "FavTests.\(UUID().uuidString)"
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("FavTests-\(UUID().uuidString)")
            defer { cleanTempStore(suite: suite, dir: dir) }
            let store = makeStore(suiteName: suite, directory: dir)

            let aStarted = AsyncLatch()
            let aRelease = AsyncLatch()
            let bStarted = AsyncLatch()
            let bRelease = AsyncLatch()

            store.bookmarkDetailHandler = { account, _ in
                if account == 101 {
                    aStarted.signal()
                    await aRelease.wait()
                    return BookmarkDetail(saved: nil, suggestions: [])
                }
                bStarted.signal()
                await bRelease.wait()
                return BookmarkDetail(saved: BookmarkSelection(visibility: .private), suggestions: [])
            }
            store.bookmarkChangeHandler = { _, _, _, _ in }

            store.toggle(work(888))
            await aStarted.wait()
            XCTAssertTrue(store.syncing(888))

            // 切到 B 账号（resetAccount 取消旧任务并清跟踪表），立即同步同一 id。
            await loginSharedAccount(202)
            store.resetAccount(202)
            store.toggle(work(888))
            await bStarted.wait()
            XCTAssertTrue(store.syncing(888), "B 的新同步任务正在运行")

            // A 的旧任务现在才姗姗返回并执行收尾清理。
            aRelease.signal()
            try? await Task.sleep(nanoseconds: 100_000_000)
            XCTAssertTrue(store.syncing(888), "旧任务的清理不能误删新任务的 pendingIDs / pendingTasks")

            bRelease.signal()
            let finished = await waitUntil { !store.syncing(888) }
            XCTAssertTrue(finished)
            // B 此时看到的是已收藏项，执行的是取消收藏；关键是不被 A 的旧清理打断。
            XCTAssertFalse(store.contains(888), "B 的取消收藏任务应完整执行到结束")
        }
    }
}

// MARK: - FeedViewModel

@MainActor
final class FeedViewModelStateTests: XCTestCase {

    func testCloudWatchRefreshCancellationDoesNotClearNewerLoadingState() async {
        let vm = FeedViewModel()
        vm.setOwner(101)

        let callCount = LockedBox(0)
        let firstStarted = AsyncLatch()
        let firstRelease = AsyncLatch()
        let secondStarted = AsyncLatch()
        let secondRelease = AsyncLatch()

        vm.cloudWatchLoader = {
            let n = callCount.update { v -> Int in
                v += 1
                return v
            }
            if n == 1 {
                firstStarted.signal()
                await firstRelease.wait()
                return [CloudWatchSeries(ref: SeriesRef(id: 1, title: "old", novel: true))]
            }
            secondStarted.signal()
            await secondRelease.wait()
            return [CloudWatchSeries(ref: SeriesRef(id: 2, title: "new", novel: true))]
        }

        let first = Task { await vm.refreshCloudWatchAsync() }
        await firstStarted.wait()
        XCTAssertTrue(vm.cloudWatchLoading)

        let second = Task { await vm.refreshCloudWatchAsync() }
        await secondStarted.wait()
        XCTAssertTrue(vm.cloudWatchLoading)

        // 放行已被取消的第一次请求，验证它不会把新请求的 loading 状态清成 false 或写入旧数据。
        firstRelease.signal()
        await first.value
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(vm.cloudWatchLoading, "旧云端追更任务取消后不能覆盖新任务的 loading 状态")
        XCTAssertTrue(vm.cloudWatch.isEmpty)

        secondRelease.signal()
        await second.value
        XCTAssertFalse(vm.cloudWatchLoading)
        XCTAssertTrue(vm.cloudWatchLoaded)
        XCTAssertEqual(vm.cloudWatch.map(\.ref.id), [2])
    }

    func testSetOwnerCancelsInFlightMypixivAndLatestJobs() async {
        let vm = FeedViewModel()
        vm.setOwner(101)

        let mypixivStarted = AsyncLatch()
        let mypixivCancelled = LockedBox(false)
        let newWorksStarted = AsyncLatch()
        let newWorksCancelled = LockedBox(false)

        let makeIllust: @Sendable (Int64) -> Illust = { id in
            Illust(
                rank: 0,
                id: id,
                title: "stale",
                userName: "author",
                userId: 1,
                tags: [],
                width: 800,
                height: 600,
                viewCount: 0,
                thumbUrl: ""
            )
        }

        vm.mypixivWorksLoader = { _ in
            mypixivStarted.signal()
            do {
                try await Task.sleep(nanoseconds: 5_000_000_000)
            } catch {
                mypixivCancelled.set(true)
                throw error
            }
            return RecommendBatch(items: [makeIllust(99)], nextUrl: nil)
        }
        vm.newIllustsLoader = { _, _ in
            newWorksStarted.signal()
            do {
                try await Task.sleep(nanoseconds: 5_000_000_000)
            } catch {
                newWorksCancelled.set(true)
                throw error
            }
            return RecommendBatch(items: [makeIllust(88)], nextUrl: nil)
        }

        let t1 = Task { await vm.refreshMypixivWorksAsync() }
        let t2 = Task { await vm.refreshNewWorksAsync() }
        await mypixivStarted.wait()
        await newWorksStarted.wait()

        // 切号应真正取消这两个在途任务，且不留脏数据。
        vm.setOwner(202)
        await t1.value
        await t2.value

        XCTAssertTrue(mypixivCancelled.get(), "切号必须取消在途 mypixivWorksJob")
        XCTAssertTrue(newWorksCancelled.get(), "切号必须取消在途 newWorksJob")
        XCTAssertTrue(vm.mypixivWorks.isEmpty)
        XCTAssertTrue(vm.newWorks.isEmpty)
        XCTAssertFalse(vm.mypixivWorksLoading)
        XCTAssertFalse(vm.newWorksLoading)
    }

    func testMypixivAndLatestErrorsExposeErrorInsteadOfEndReached() async {
        let vm = FeedViewModel()
        vm.setOwner(101)
        vm.mypixivWorksLoader = { _ in throw PixivError.http(503) }
        vm.mypixivNovelsLoader = { _ in throw PixivError.http(503) }
        vm.newIllustsLoader = { _, _ in throw PixivError.http(503) }
        vm.newNovelsLoader = { _ in throw PixivError.http(503) }

        await vm.refreshMypixivWorksAsync()
        await vm.refreshMypixivNovelsAsync()
        await vm.refreshNewWorksAsync()
        await vm.refreshNewNovelsAsync()

        XCTAssertNotNil(vm.mypixivWorksError)
        XCTAssertFalse(vm.mypixivWorksEnd, "失败不应伪装成已到底")
        XCTAssertNotNil(vm.mypixivNovelsError)
        XCTAssertFalse(vm.mypixivNovelsEnd)
        XCTAssertNotNil(vm.newWorksError)
        XCTAssertFalse(vm.newWorksEnd)
        XCTAssertNotNil(vm.newNovelsError)
        XCTAssertFalse(vm.newNovelsEnd)
    }
}

// MARK: - DiskImageCache

final class DiskImageCacheTrimTests: XCTestCase {

    func testTrimDirectoryEvictsOldestUntilTarget() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("DiskCacheTrim-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let now = Date()
        let files: [(String, Int, TimeInterval)] = [
            ("oldest", 400, -300),
            ("middle", 400, -200),
            ("newest", 400, -100),
        ]
        for (name, size, offset) in files {
            let url = dir.appendingPathComponent(name)
            try Data(repeating: 0xAB, count: size).write(to: url)
            try fm.setAttributes([.modificationDate: now.addingTimeInterval(offset)], ofItemAtPath: url.path)
        }

        // 未超限时不应删除任何文件。
        let unchanged = DiskImageCache.trimDirectory(at: dir, limitBytes: 2000, targetBytes: 1000)
        XCTAssertEqual(unchanged, 1200)
        XCTAssertTrue(fm.fileExists(atPath: dir.appendingPathComponent("oldest").path))

        // 超出上限 1000，淘汰到 <= 800：应只删除 oldest，保留 middle 和 newest。
        let remaining = DiskImageCache.trimDirectory(at: dir, limitBytes: 1000, targetBytes: 800)
        XCTAssertEqual(remaining, 800)
        XCTAssertFalse(fm.fileExists(atPath: dir.appendingPathComponent("oldest").path))
        XCTAssertTrue(fm.fileExists(atPath: dir.appendingPathComponent("middle").path))
        XCTAssertTrue(fm.fileExists(atPath: dir.appendingPathComponent("newest").path))
    }
}
