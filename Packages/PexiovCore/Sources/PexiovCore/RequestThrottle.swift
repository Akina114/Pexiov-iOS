import Foundation

/// 网络请求通道：同一通道共享并发上限、最小发起间隔与 429 全局限流冷却。
public enum RequestLane: String, CaseIterable, Sendable {
    /// pixiv OAuth 登录 / 续期（oauth.secure.pixiv.net），与业务 API 隔离，
    /// 避免批量请求触发 429 冷却时连带阻塞令牌刷新。
    case pixivAuth
    /// pixiv 接口（app-api.pixiv.net / www.pixiv.net）。
    case pixivAPI
    /// 图片 CDN（i.pximg.net 等）。
    case pixivImage
    /// AI 翻译 / 模型列表（OpenAI 兼容接口、Ollama）。
    case ai
    /// 其它站点（pixivision 等）。
    case web

    /// 按主机名归类：pixiv API / pixiv 图片 CDN / 其它。
    public static func resolve(_ url: URL?) -> RequestLane {
        guard let host = url?.host?.lowercased() else { return .web }
        if host == "oauth.secure.pixiv.net" { return .pixivAuth }
        if host == "pximg.net" || host.hasSuffix(".pximg.net") { return .pixivImage }
        if host == "pixiv.net" || host.hasSuffix(".pixiv.net") { return .pixivAPI }
        return .web
    }
}

/// 单条通道的节流策略。
public struct RequestLanePolicy: Sendable, Equatable {
    /// 同时在途的请求上限。
    public var maxConcurrent: Int
    /// 相邻两次请求发起的最小间隔（秒），用于削平突发。
    public var minInterval: TimeInterval
    /// 429 退避基数（秒），按连续 429 次数指数增长。
    public var baseBackoff: TimeInterval
    /// 单次 429 冷却上限（秒），同时约束 Retry-After 的等待。
    public var maxBackoff: TimeInterval
    /// 429 自动重试次数（不含首次请求）。
    public var maxRetries: Int
    /// 冷却随机抖动上限（秒），避免多端同时恢复后再撞车。
    public var jitter: TimeInterval

    public init(
        maxConcurrent: Int,
        minInterval: TimeInterval,
        baseBackoff: TimeInterval,
        maxBackoff: TimeInterval,
        maxRetries: Int,
        jitter: TimeInterval = 0.25
    ) {
        self.maxConcurrent = max(1, maxConcurrent)
        self.minInterval = max(0, minInterval)
        self.baseBackoff = max(0, baseBackoff)
        self.maxBackoff = max(baseBackoff, maxBackoff)
        self.maxRetries = max(0, maxRetries)
        self.jitter = max(0, jitter)
    }
}

public extension RequestLane {
    /// 默认策略：pixiv 接口 2 路并发 + 每 250ms 至多一次新请求；图片 6 路并发；其它站点 2 路。
    var policy: RequestLanePolicy {
        switch self {
        case .pixivAuth:
            // 令牌刷新要尽快完成且不能被业务 API 的 429 冷却拖住；自身只做一次轻量重试。
            return RequestLanePolicy(
                maxConcurrent: 2,
                minInterval: 0.1,
                baseBackoff: 1.5,
                maxBackoff: 15,
                maxRetries: 1
            )
        case .pixivAPI:
            return RequestLanePolicy(
                maxConcurrent: 2,
                minInterval: 0.25,
                baseBackoff: 2,
                maxBackoff: 20,
                maxRetries: 2
            )
        case .pixivImage:
            return RequestLanePolicy(
                maxConcurrent: 6,
                minInterval: 0.03,
                baseBackoff: 1.5,
                maxBackoff: 15,
                maxRetries: 2
            )
        case .ai:
            // 3 路与小说批量并发一致；429 常见于服务商短时配额，冷却后重试一次。
            return RequestLanePolicy(
                maxConcurrent: 3,
                minInterval: 0.2,
                baseBackoff: 4,
                maxBackoff: 30,
                maxRetries: 1,
                jitter: 0.5
            )
        case .web:
            return RequestLanePolicy(
                maxConcurrent: 2,
                minInterval: 0.2,
                baseBackoff: 2,
                maxBackoff: 20,
                maxRetries: 1
            )
        }
    }
}

/// 全应用共用的请求节流器：并发闸门 + 发起间隔 + 429 全通道冷却。
/// 任一请求收到 429 后会把整条通道的冷却时间推后，其余排队请求一起等待，
/// 避免「一个被限流、其它请求继续打」触发更长的封禁。
public actor RequestThrottle {
    public static let shared = RequestThrottle()

    private final class Waiter: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Bool, Never>?
        private var granted = false
        private var cancelled = false

        func attach(_ continuation: CheckedContinuation<Bool, Never>) {
            lock.lock()
            if granted {
                lock.unlock()
                continuation.resume(returning: true)
                return
            }
            if cancelled {
                lock.unlock()
                continuation.resume(returning: false)
                return
            }
            self.continuation = continuation
            lock.unlock()
        }

        /// 发放名额；已被取消则返回 false（名额未消耗）。
        func grant() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !granted, !cancelled else { return false }
            granted = true
            let continuation = self.continuation
            self.continuation = nil
            continuation?.resume(returning: true)
            return true
        }

        func cancel() {
            lock.lock()
            if granted || cancelled {
                lock.unlock()
                return
            }
            cancelled = true
            let continuation = self.continuation
            self.continuation = nil
            lock.unlock()
            continuation?.resume(returning: false)
        }
    }

    private struct LaneState {
        var active = 0
        var queue: [Waiter] = []
        var nextStart: Date = .distantPast
        var cooldownUntil: Date = .distantPast
        var strikes = 0
        var pumping = false
    }

    private let policies: [RequestLane: RequestLanePolicy]
    private var states: [RequestLane: LaneState] = [:]

    public init(policies: [RequestLane: RequestLanePolicy] = [:]) {
        var merged: [RequestLane: RequestLanePolicy] = [:]
        for lane in RequestLane.allCases {
            merged[lane] = policies[lane] ?? lane.policy
        }
        self.policies = merged
    }

    public func policy(for lane: RequestLane) -> RequestLanePolicy {
        policies[lane] ?? lane.policy
    }

    /// 申请一个可发起请求的名额；返回即占用一个并发位，用完必须 `release`。
    /// 排队或冷却期间任务被取消会抛出 `CancellationError`，不会继续发请求。
    public func acquire(_ lane: RequestLane) async throws {
        try Task.checkCancellation()
        let waiter = Waiter()
        var state = states[lane] ?? LaneState()
        state.queue.append(waiter)
        states[lane] = state
        pump(lane)
        let granted = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                waiter.attach(continuation)
            }
        } onCancel: {
            waiter.cancel()
            Task { await self.wake(lane) }
        }
        guard granted else { throw CancellationError() }
        if Task.isCancelled {
            release(lane)
            throw CancellationError()
        }
    }

    public func release(_ lane: RequestLane) {
        guard var state = states[lane] else { return }
        state.active = max(0, state.active - 1)
        states[lane] = state
        pump(lane)
    }

    /// 记录一次 429：按连续次数指数退避，并读取 Retry-After（若比退避更长则优先）。
    public func recordRateLimit(_ lane: RequestLane, retryAfter: TimeInterval?) {
        var state = states[lane] ?? LaneState()
        let policy = policy(for: lane)
        state.strikes = min(state.strikes + 1, 8)
        let exponential = policy.baseBackoff * pow(2, Double(state.strikes - 1))
        let retryDelay = min(max(retryAfter ?? 0, 0), policy.maxBackoff)
        let delay = min(max(exponential, retryDelay), policy.maxBackoff)
        let jitter = policy.jitter > 0 ? Double.random(in: 0...policy.jitter) : 0
        let until = Date().addingTimeInterval(min(delay + jitter, policy.maxBackoff))
        state.cooldownUntil = max(state.cooldownUntil, until)
        states[lane] = state
    }

    /// 有请求成功：清空连续 429 计数，下次 429 从基础退避重新开始。
    public func recordSuccess(_ lane: RequestLane) {
        states[lane]?.strikes = 0
    }

    /// 当前冷却截止时间（供测试/诊断）。
    public func cooldownRemaining(_ lane: RequestLane, now: Date = Date()) -> TimeInterval {
        guard let state = states[lane] else { return 0 }
        return max(0, state.cooldownUntil.timeIntervalSince(now))
    }

    private func wake(_ lane: RequestLane) {
        pump(lane)
    }

    private func pump(_ lane: RequestLane) {
        guard var state = states[lane], !state.pumping else { return }
        let policy = policy(for: lane)
        while !state.queue.isEmpty {
            let now = Date()
            let gate = max(state.nextStart, state.cooldownUntil)
            if gate > now {
                state.pumping = true
                states[lane] = state
                schedulePump(lane, after: gate.timeIntervalSince(now))
                return
            }
            guard state.active < policy.maxConcurrent else {
                states[lane] = state
                return
            }
            let waiter = state.queue.removeFirst()
            guard waiter.grant() else { continue }
            state.active += 1
            state.nextStart = now.addingTimeInterval(policy.minInterval)
        }
        states[lane] = state
    }

    private func schedulePump(_ lane: RequestLane, after delay: TimeInterval) {
        let nanos = UInt64(max(0.001, delay) * 1_000_000_000)
        Task.detached { [weak self] in
            try? await Task.sleep(nanoseconds: nanos)
            await self?.timerFired(lane)
        }
    }

    private func timerFired(_ lane: RequestLane) {
        states[lane]?.pumping = false
        pump(lane)
    }
}

/// 带节流与 429 重试的 URLSession 包装。对外接口与 `URLSession.data(for:)` 一致（只暴露用到的部分）。
/// - 每次请求按通道排队，受并发上限与最小发起间隔约束；
/// - 429 时把整条通道冷却后自动重试（读取 `Retry-After`，否则指数退避）；
/// - 相同 GET 并发请求共享一个在途任务，避免重复打同一个接口。
public final class ThrottledSession: @unchecked Sendable {
    public typealias Response = (Data, URLResponse)

    private final class InFlight: @unchecked Sendable {
        let id: UUID
        let task: Task<Response, Error>
        var waiters: Set<UUID> = []
        var finished = false

        init(id: UUID, task: Task<Response, Error>) {
            self.id = id
            self.task = task
        }
    }

    private let session: URLSession
    private let throttle: RequestThrottle
    private let laneResolver: @Sendable (URLRequest) -> RequestLane
    private let coalesce: Bool
    private let lock = NSLock()
    private var inFlight: [String: InFlight] = [:]

    public init(
        session: URLSession,
        lane: RequestLane,
        throttle: RequestThrottle = .shared,
        coalesce: Bool = true
    ) {
        self.session = session
        self.throttle = throttle
        self.laneResolver = { _ in lane }
        self.coalesce = coalesce
    }

    public init(
        session: URLSession,
        throttle: RequestThrottle = .shared,
        coalesce: Bool = true,
        laneResolver: @escaping @Sendable (URLRequest) -> RequestLane
    ) {
        self.session = session
        self.throttle = throttle
        self.laneResolver = laneResolver
        self.coalesce = coalesce
    }

    public func data(for request: URLRequest) async throws -> Response {
        guard coalesce, let key = Self.coalesceKey(request) else {
            return try await perform(request)
        }
        let waiterID = UUID()
        let entry = joinOrCreate(key: key, request: request, waiterID: waiterID)
        do {
            let result = try await withTaskCancellationHandler {
                try await entry.task.value
            } onCancel: {
                self.withdrawWaiter(key: key, entryID: entry.id, waiterID: waiterID)
            }
            try Task.checkCancellation()
            return result
        } catch {
            withdrawWaiter(key: key, entryID: entry.id, waiterID: waiterID)
            throw error
        }
    }

    /// 同步加锁：同一 GET key 已在途则共享；否则新建任务并登记。最后一个等待者取消时会取消底层请求，
    /// 避免界面快速切走后仍在冷却重试里空耗配额。
    private func joinOrCreate(key: String, request: URLRequest, waiterID: UUID) -> InFlight {
        lock.lock()
        defer { lock.unlock() }
        if let existing = inFlight[key] {
            existing.waiters.insert(waiterID)
            return existing
        }
        let id = UUID()
        let created = Task { [weak self] () -> Response in
            guard let self else { throw CancellationError() }
            do {
                let result = try await self.perform(request)
                self.finishInFlight(key: key, id: id)
                return result
            } catch {
                self.finishInFlight(key: key, id: id)
                throw error
            }
        }
        let entry = InFlight(id: id, task: created)
        entry.waiters.insert(waiterID)
        inFlight[key] = entry
        return entry
    }

    private func withdrawWaiter(key: String, entryID: UUID, waiterID: UUID) {
        var taskToCancel: Task<Response, Error>?
        lock.lock()
        if let entry = inFlight[key], entry.id == entryID {
            entry.waiters.remove(waiterID)
            if entry.waiters.isEmpty, !entry.finished {
                inFlight.removeValue(forKey: key)
                taskToCancel = entry.task
            }
        }
        lock.unlock()
        taskToCancel?.cancel()
    }

    private func finishInFlight(key: String, id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        guard let entry = inFlight[key], entry.id == id else { return }
        entry.finished = true
        inFlight.removeValue(forKey: key)
    }

    private func perform(_ request: URLRequest) async throws -> Response {
        let lane = laneResolver(request)
        let policy = await throttle.policy(for: lane)
        var attempt = 0
        while true {
            try Task.checkCancellation()
            try await throttle.acquire(lane)
            do {
                let (data, response) = try await session.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                if code == 429 {
                    await throttle.recordRateLimit(lane, retryAfter: Self.retryAfter(from: response))
                    await throttle.release(lane)
                    if attempt < policy.maxRetries {
                        attempt += 1
                        continue
                    }
                    return (data, response)
                }
                if (200..<300).contains(code) {
                    await throttle.recordSuccess(lane)
                }
                await throttle.release(lane)
                return (data, response)
            } catch {
                await throttle.release(lane)
                throw error
            }
        }
    }

    /// 流式下载：把响应体直接写入临时文件，避免整张原图常驻内存。
    /// 与 `data(for:)` 共用同一通道的并发闸门、发起间隔与 429 冷却重试；
    /// 不参与 GET 在途合并（每个下载任务都需要自己可移动的临时文件）。
    /// 返回的临时文件归调用方所有，使用完必须移动或删除。
    public func download(for request: URLRequest) async throws -> (URL, URLResponse) {
        let lane = laneResolver(request)
        let policy = await throttle.policy(for: lane)
        var attempt = 0
        while true {
            try Task.checkCancellation()
            try await throttle.acquire(lane)
            let tempURL: URL
            let response: URLResponse
            do {
                (tempURL, response) = try await session.download(for: request)
            } catch {
                await throttle.release(lane)
                throw error
            }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 429 {
                await throttle.recordRateLimit(lane, retryAfter: Self.retryAfter(from: response))
                await throttle.release(lane)
                if attempt < policy.maxRetries {
                    try? FileManager.default.removeItem(at: tempURL)
                    attempt += 1
                    continue
                }
                if Task.isCancelled {
                    try? FileManager.default.removeItem(at: tempURL)
                    throw CancellationError()
                }
                return (tempURL, response)
            }
            if (200..<300).contains(code) {
                await throttle.recordSuccess(lane)
            }
            await throttle.release(lane)
            if Task.isCancelled {
                try? FileManager.default.removeItem(at: tempURL)
                throw CancellationError()
            }
            return (tempURL, response)
        }
    }

    /// 解析 `Retry-After`：秒数或 HTTP 日期；缺失/非法返回 nil。
    public static func retryAfter(from response: URLResponse?) -> TimeInterval? {
        guard let http = response as? HTTPURLResponse,
              let raw = http.value(forHTTPHeaderField: "Retry-After")?
                  .trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        if let seconds = TimeInterval(raw) {
            return max(0, seconds)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        for format in [
            "EEE, dd MMM yyyy HH:mm:ss zzz",
            "EEEE, dd-MMM-yy HH:mm:ss zzz",
            "EEE MMM d HH:mm:ss yyyy",
        ] {
            formatter.dateFormat = format
            if let date = formatter.date(from: raw) {
                return max(0, date.timeIntervalSinceNow)
            }
        }
        return nil
    }

    private static func coalesceKey(_ request: URLRequest) -> String? {
        let method = (request.httpMethod ?? "GET").uppercased()
        guard method == "GET", let url = request.url else { return nil }
        let auth = request.value(forHTTPHeaderField: "Authorization") ?? ""
        let cookie = request.value(forHTTPHeaderField: "Cookie") ?? ""
        let lang = request.value(forHTTPHeaderField: "Accept-Language") ?? ""
        let ua = request.value(forHTTPHeaderField: "User-Agent") ?? ""
        let range = request.value(forHTTPHeaderField: "Range") ?? ""
        let accept = request.value(forHTTPHeaderField: "Accept") ?? ""
        return [method, url.absoluteString, auth, cookie, lang, ua, range, accept]
            .joined(separator: "\u{1F}")
    }
}
