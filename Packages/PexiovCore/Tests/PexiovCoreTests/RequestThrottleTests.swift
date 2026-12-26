import Foundation
import Testing
@testable import PexiovCore

// MARK: - 测试辅助

private func testPolicy(
    maxConcurrent: Int = 2,
    minInterval: TimeInterval = 0,
    baseBackoff: TimeInterval = 0.05,
    maxBackoff: TimeInterval = 0.1,
    maxRetries: Int = 2,
    jitter: TimeInterval = 0
) -> RequestLanePolicy {
    RequestLanePolicy(
        maxConcurrent: maxConcurrent,
        minInterval: minInterval,
        baseBackoff: baseBackoff,
        maxBackoff: maxBackoff,
        maxRetries: maxRetries,
        jitter: jitter
    )
}

private actor ActiveCounter {
    private var active = 0
    private(set) var maxActive = 0
    private(set) var total = 0

    func enter() {
        active += 1
        total += 1
        maxActive = max(maxActive, active)
    }

    func leave() {
        active -= 1
    }
}

private struct StubResponse: Sendable {
    let status: Int
    let headers: [String: String]
    let data: Data
    let delay: TimeInterval
}

private final class StubCenter: @unchecked Sendable {
    static let shared = StubCenter()
    typealias Handler = @Sendable (URLRequest, Int) -> StubResponse

    private let lock = NSLock()
    private var handlers: [String: Handler] = [:]
    private var counts: [String: Int] = [:]

    func register(_ key: String, handler: @escaping Handler) {
        lock.lock()
        handlers[key] = handler
        counts[key] = 0
        lock.unlock()
    }

    func unregister(_ key: String) {
        lock.lock()
        handlers.removeValue(forKey: key)
        counts.removeValue(forKey: key)
        lock.unlock()
    }

    func callCount(_ key: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return counts[key] ?? 0
    }

    func next(_ key: String, request: URLRequest) -> StubResponse? {
        lock.lock()
        guard let handler = handlers[key] else {
            lock.unlock()
            return nil
        }
        let index = counts[key] ?? 0
        counts[key] = index + 1
        lock.unlock()
        return handler(request, index)
    }
}

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "stub.example"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url,
              let stub = StubCenter.shared.next(url.absoluteString, request: request) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        if stub.delay > 0 {
            Thread.sleep(forTimeInterval: stub.delay)
        }
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: stub.status,
            httpVersion: "HTTP/1.1",
            headerFields: stub.headers
        ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !stub.data.isEmpty {
            client?.urlProtocol(self, didLoad: stub.data)
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private func makeStubSession() -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    config.timeoutIntervalForRequest = 5
    config.timeoutIntervalForResource = 10
    return URLSession(configuration: config)
}

private func stubURL(_ suffix: String = UUID().uuidString) -> URL {
    URL(string: "https://stub.example/\(suffix)")!
}

// MARK: - Retry-After

@Suite struct RetryAfterParsingTests {
    @Test func parsesSeconds() {
        let response = HTTPURLResponse(
            url: URL(string: "https://www.pixiv.net/")!,
            statusCode: 429,
            httpVersion: "HTTP/1.1",
            headerFields: ["Retry-After": "3"]
        )
        #expect(ThrottledSession.retryAfter(from: response) == 3)
    }

    @Test func parsesHTTPDate() {
        let target = Date().addingTimeInterval(2)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        let response = HTTPURLResponse(
            url: URL(string: "https://www.pixiv.net/")!,
            statusCode: 429,
            httpVersion: "HTTP/1.1",
            headerFields: ["Retry-After": formatter.string(from: target)]
        )
        let parsed = ThrottledSession.retryAfter(from: response)
        #expect(parsed != nil)
        if let parsed {
            #expect(parsed >= 0.5 && parsed <= 4)
        }
    }

    @Test func ignoresMissingOrInvalidHeader() {
        let missing = HTTPURLResponse(
            url: URL(string: "https://www.pixiv.net/")!,
            statusCode: 429,
            httpVersion: "HTTP/1.1",
            headerFields: [:]
        )
        #expect(ThrottledSession.retryAfter(from: missing) == nil)

        let invalid = HTTPURLResponse(
            url: URL(string: "https://www.pixiv.net/")!,
            statusCode: 429,
            httpVersion: "HTTP/1.1",
            headerFields: ["Retry-After": "soon"]
        )
        #expect(ThrottledSession.retryAfter(from: invalid) == nil)
        #expect(ThrottledSession.retryAfter(from: nil) == nil)
    }
}

// MARK: - RequestThrottle

@Suite struct RequestThrottleTests {
    @Test func concurrencyLimitCapsInFlight() async {
        let throttle = RequestThrottle(policies: [.pixivAPI: testPolicy(maxConcurrent: 2, minInterval: 0)])
        let counter = ActiveCounter()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    guard (try? await throttle.acquire(.pixivAPI)) != nil else { return }
                    await counter.enter()
                    try? await Task.sleep(nanoseconds: 25_000_000)
                    await counter.leave()
                    await throttle.release(.pixivAPI)
                }
            }
        }
        #expect(await counter.maxActive == 2)
        #expect(await counter.total == 8)
    }

    @Test func minIntervalPacesRequestStarts() async {
        let throttle = RequestThrottle(policies: [.pixivAPI: testPolicy(maxConcurrent: 4, minInterval: 0.06)])
        let clock = ContinuousClock()
        let elapsed = await clock.measure {
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<4 {
                    group.addTask {
                        guard (try? await throttle.acquire(.pixivAPI)) != nil else { return }
                        await throttle.release(.pixivAPI)
                    }
                }
            }
        }
        // 4 次发起至少跨 3 个间隔 = 180ms。
        #expect(elapsed >= .milliseconds(150))
    }

    @Test func rateLimitUsesExponentialBackoffAndCaps() async {
        let throttle = RequestThrottle(
            policies: [.pixivAPI: testPolicy(baseBackoff: 0.1, maxBackoff: 0.5, jitter: 0)]
        )
        await throttle.recordRateLimit(.pixivAPI, retryAfter: nil)
        let first = await throttle.cooldownRemaining(.pixivAPI)
        #expect(first > 0.05 && first <= 0.11)

        await throttle.recordRateLimit(.pixivAPI, retryAfter: nil)
        let second = await throttle.cooldownRemaining(.pixivAPI)
        #expect(second > 0.15 && second <= 0.21)

        // Retry-After 比指数退避更长时优先采用，但不超过 maxBackoff。
        await throttle.recordRateLimit(.pixivAPI, retryAfter: 10)
        let capped = await throttle.cooldownRemaining(.pixivAPI)
        #expect(capped > 0.4 && capped <= 0.5)
    }

    @Test func rateLimitCooldownDelaysNextAcquire() async {
        let throttle = RequestThrottle(
            policies: [.pixivAPI: testPolicy(maxConcurrent: 2, baseBackoff: 0.12, maxBackoff: 0.5, jitter: 0)]
        )
        guard (try? await throttle.acquire(.pixivAPI)) != nil else {
            Issue.record("initial acquire failed")
            return
        }
        await throttle.recordRateLimit(.pixivAPI, retryAfter: nil)
        await throttle.release(.pixivAPI)

        let clock = ContinuousClock()
        let elapsed = await clock.measure {
            guard (try? await throttle.acquire(.pixivAPI)) != nil else { return }
            await throttle.release(.pixivAPI)
        }
        #expect(elapsed >= .milliseconds(100))
    }

    @Test func successResetsBackoffStrikes() async {
        let throttle = RequestThrottle(
            policies: [.pixivAPI: testPolicy(baseBackoff: 0.2, maxBackoff: 1, jitter: 0)]
        )
        await throttle.recordRateLimit(.pixivAPI, retryAfter: nil)
        let first = await throttle.cooldownRemaining(.pixivAPI)
        #expect(first > 0.1 && first <= 0.25)

        await throttle.recordSuccess(.pixivAPI)
        await throttle.recordRateLimit(.pixivAPI, retryAfter: nil)
        let afterSuccess = await throttle.cooldownRemaining(.pixivAPI)
        // 成功后重置连续计数：再次 429 回到基础退避 0.2s，而不是继续翻倍。
        #expect(afterSuccess > 0.1 && afterSuccess <= 0.25)
    }

    @Test func cancelledWaiterReleasesItself() async throws {
        let throttle = RequestThrottle(
            policies: [.web: testPolicy(maxConcurrent: 1, minInterval: 0, maxRetries: 0)]
        )
        try await throttle.acquire(.web) // 占住唯一名额

        let waiting = Task { try await throttle.acquire(.web) }
        try await Task.sleep(nanoseconds: 40_000_000)
        waiting.cancel()
        let result = await waiting.result
        switch result {
        case .success:
            Issue.record("cancelled waiter should not be granted a slot")
        case .failure:
            break
        }

        // 取消后名额仍归持有者；释放后下一个请求能立即拿到，说明计数没漏。
        await throttle.release(.web)
        let clock = ContinuousClock()
        let elapsed = await clock.measure {
            try? await throttle.acquire(.web)
            await throttle.release(.web)
        }
        #expect(elapsed < .milliseconds(200))
    }
}

// MARK: - ThrottledSession

@Suite struct ThrottledSessionTests {
    @Test func retriesOn429ThenSucceeds() async throws {
        let url = stubURL()
        let key = url.absoluteString
        StubCenter.shared.register(key) { _, index in
            if index == 0 {
                return StubResponse(status: 429, headers: ["Retry-After": "0"], data: Data(), delay: 0)
            }
            return StubResponse(status: 200, headers: [:], data: Data("ok".utf8), delay: 0)
        }
        defer { StubCenter.shared.unregister(key) }

        let throttle = RequestThrottle(
            policies: [.pixivAPI: testPolicy(minInterval: 0, baseBackoff: 0.02, maxBackoff: 0.05, maxRetries: 2)]
        )
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let client = ThrottledSession(session: session, lane: .pixivAPI, throttle: throttle)

        let (data, response) = try await client.data(for: URLRequest(url: url))
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        #expect(String(data: data, encoding: .utf8) == "ok")
        #expect(StubCenter.shared.callCount(key) == 2)
    }

    @Test func returns429AfterRetriesExhausted() async throws {
        let url = stubURL()
        let key = url.absoluteString
        StubCenter.shared.register(key) { _, _ in
            StubResponse(status: 429, headers: [:], data: Data(), delay: 0)
        }
        defer { StubCenter.shared.unregister(key) }

        let throttle = RequestThrottle(
            policies: [.pixivAPI: testPolicy(minInterval: 0, baseBackoff: 0.02, maxBackoff: 0.05, maxRetries: 1)]
        )
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let client = ThrottledSession(session: session, lane: .pixivAPI, throttle: throttle)

        let (_, response) = try await client.data(for: URLRequest(url: url))
        #expect((response as? HTTPURLResponse)?.statusCode == 429)
        #expect(StubCenter.shared.callCount(key) == 2)
    }

    @Test func coalescesConcurrentIdenticalGETs() async throws {
        let url = stubURL()
        let key = url.absoluteString
        StubCenter.shared.register(key) { _, _ in
            StubResponse(status: 200, headers: [:], data: Data("shared".utf8), delay: 0.15)
        }
        defer { StubCenter.shared.unregister(key) }

        let throttle = RequestThrottle(
            policies: [.pixivAPI: testPolicy(maxConcurrent: 2, minInterval: 0, maxRetries: 0)]
        )
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let client = ThrottledSession(session: session, lane: .pixivAPI, throttle: throttle)

        async let first = client.data(for: URLRequest(url: url))
        async let second = client.data(for: URLRequest(url: url))
        let (a, b) = try await (first, second)
        #expect(String(data: a.0, encoding: .utf8) == "shared")
        #expect(String(data: b.0, encoding: .utf8) == "shared")
        #expect(StubCenter.shared.callCount(key) == 1)
    }

    @Test func doesNotCoalesceGETsWithDifferentCookieHeaders() async throws {
        let url = stubURL()
        let key = url.absoluteString
        StubCenter.shared.register(key) { _, _ in
            StubResponse(status: 200, headers: [:], data: Data("cookie".utf8), delay: 0.15)
        }
        defer { StubCenter.shared.unregister(key) }

        let throttle = RequestThrottle(
            policies: [.pixivAPI: testPolicy(maxConcurrent: 2, minInterval: 0, maxRetries: 0)]
        )
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let client = ThrottledSession(session: session, lane: .pixivAPI, throttle: throttle)

        func makeRequest(cookie: String) -> URLRequest {
            var request = URLRequest(url: url)
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
            return request
        }
        async let first = client.data(for: makeRequest(cookie: "a=1"))
        async let second = client.data(for: makeRequest(cookie: "b=2"))
        let (a, b) = try await (first, second)
        #expect(String(data: a.0, encoding: .utf8) == "cookie")
        #expect(String(data: b.0, encoding: .utf8) == "cookie")
        #expect(StubCenter.shared.callCount(key) == 2)
    }

    @Test func doesNotCoalescePOSTRequests() async throws {
        let url = stubURL()
        let key = url.absoluteString
        StubCenter.shared.register(key) { _, _ in
            StubResponse(status: 200, headers: [:], data: Data("post".utf8), delay: 0.1)
        }
        defer { StubCenter.shared.unregister(key) }

        let throttle = RequestThrottle(
            policies: [.pixivAPI: testPolicy(maxConcurrent: 2, minInterval: 0, maxRetries: 0)]
        )
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let client = ThrottledSession(session: session, lane: .pixivAPI, throttle: throttle)

        func makeRequest() -> URLRequest {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.httpBody = Data("x".utf8)
            return request
        }
        async let first = client.data(for: makeRequest())
        async let second = client.data(for: makeRequest())
        _ = try await (first, second)
        #expect(StubCenter.shared.callCount(key) == 2)
    }

    @Test func laneResolverRoutesPixivHosts() {
        #expect(RequestLane.resolve(URL(string: "https://oauth.secure.pixiv.net/auth/token")) == .pixivAuth)
        #expect(RequestLane.resolve(URL(string: "https://app-api.pixiv.net/v1/illust/recommended")) == .pixivAPI)
        #expect(RequestLane.resolve(URL(string: "https://www.pixiv.net/ajax/search/artworks/x")) == .pixivAPI)
        #expect(RequestLane.resolve(URL(string: "https://i.pximg.net/img-master/img/1_p0_master1200.jpg")) == .pixivImage)
        #expect(RequestLane.resolve(URL(string: "https://www.pixivision.net/zh/")) == .web)
        #expect(RequestLane.resolve(nil) == .web)
    }

    @Test func authLaneCooldownIsIndependentFromAPILane() async throws {
        let throttle = RequestThrottle(policies: [
            .pixivAPI: testPolicy(maxConcurrent: 2, minInterval: 0, baseBackoff: 1.0, maxBackoff: 1.0, jitter: 0),
            .pixivAuth: testPolicy(maxConcurrent: 2, minInterval: 0, baseBackoff: 0.01, maxBackoff: 0.02, jitter: 0),
        ])
        await throttle.recordRateLimit(.pixivAPI, retryAfter: nil)
        let apiCooldown = await throttle.cooldownRemaining(.pixivAPI)
        let authCooldown = await throttle.cooldownRemaining(.pixivAuth)
        #expect(apiCooldown > 0.5)
        #expect(authCooldown == 0)

        let clock = ContinuousClock()
        let elapsed = await clock.measure {
            guard (try? await throttle.acquire(.pixivAuth)) != nil else { return }
            await throttle.release(.pixivAuth)
        }
        #expect(elapsed < .milliseconds(200))
    }

    @Test func downloadRetriesOn429ThenSucceeds() async throws {
        let url = stubURL()
        let key = url.absoluteString
        StubCenter.shared.register(key) { _, index in
            if index == 0 {
                return StubResponse(status: 429, headers: ["Retry-After": "0"], data: Data(), delay: 0)
            }
            return StubResponse(status: 200, headers: [:], data: Data("payload".utf8), delay: 0)
        }
        defer { StubCenter.shared.unregister(key) }

        let throttle = RequestThrottle(
            policies: [.pixivImage: testPolicy(minInterval: 0, baseBackoff: 0.02, maxBackoff: 0.05, maxRetries: 2)]
        )
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let client = ThrottledSession(session: session, lane: .pixivImage, throttle: throttle)

        let (tempURL, response) = try await client.download(for: URLRequest(url: url))
        defer { try? FileManager.default.removeItem(at: tempURL) }
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        #expect(try String(contentsOf: tempURL, encoding: .utf8) == "payload")
        #expect(StubCenter.shared.callCount(key) == 2)
    }

    @Test func cancellingDownloadDuringCooldownThrowsAndSkipsRequest() async throws {
        let url = stubURL()
        let key = url.absoluteString
        StubCenter.shared.register(key) { _, _ in
            StubResponse(status: 200, headers: [:], data: Data("late".utf8), delay: 0)
        }
        defer { StubCenter.shared.unregister(key) }

        let throttle = RequestThrottle(
            policies: [.pixivImage: testPolicy(minInterval: 0, baseBackoff: 1.0, maxBackoff: 1.0, jitter: 0)]
        )
        await throttle.recordRateLimit(.pixivImage, retryAfter: nil)

        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let client = ThrottledSession(session: session, lane: .pixivImage, throttle: throttle)

        let clock = ContinuousClock()
        let task = Task {
            try await client.download(for: URLRequest(url: url))
        }
        try await Task.sleep(nanoseconds: 30_000_000)
        task.cancel()
        let elapsed = await clock.measure {
            _ = await task.result
        }
        #expect(elapsed < .milliseconds(500))
        #expect(StubCenter.shared.callCount(key) == 0)
    }

    @Test func cancellingLastWaiterDropsQueuedCooldownRequest() async throws {
        let url = stubURL()
        let key = url.absoluteString
        StubCenter.shared.register(key) { _, _ in
            StubResponse(status: 200, headers: [:], data: Data("late".utf8), delay: 0)
        }
        defer { StubCenter.shared.unregister(key) }

        // 先让通道进入 1 秒冷却，请求会排在冷却里。
        let throttle = RequestThrottle(
            policies: [.pixivAPI: testPolicy(minInterval: 0, baseBackoff: 1.0, maxBackoff: 1.0, jitter: 0)]
        )
        await throttle.recordRateLimit(.pixivAPI, retryAfter: nil)

        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let client = ThrottledSession(session: session, lane: .pixivAPI, throttle: throttle)

        let clock = ContinuousClock()
        let task = Task { () -> ()? in
            _ = try await client.data(for: URLRequest(url: url))
            return nil
        }
        try await Task.sleep(nanoseconds: 30_000_000)
        task.cancel()
        let elapsed = await clock.measure {
            _ = await task.result
        }
        // 取消应立即结束，不应等完 1 秒冷却；也不应真的发出请求。
        #expect(elapsed < .milliseconds(500))
        #expect(StubCenter.shared.callCount(key) == 0)
    }
}
