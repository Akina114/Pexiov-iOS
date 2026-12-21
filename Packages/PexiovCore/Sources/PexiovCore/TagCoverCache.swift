import Foundation

/// 热门标签封面的进程内缓存（10 分钟 TTL，对应原版 `TagCoverCache.kt`）。
/// 标签封面每个标签一次小请求，反复进搜索页不必重拉；空封面不缓存，下次进页面还会重试。
public final class TagCoverCache: @unchecked Sendable {
    public static let shared = TagCoverCache()
    public static let ttl: TimeInterval = 10 * 60

    private struct Entry {
        let url: String
        let at: Date
    }

    private let lock = NSLock()
    private var entries: [String: Entry] = [:]

    public init() {}

    public func peek(_ tag: String, now: Date = Date()) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard let entry = entries[tag], now.timeIntervalSince(entry.at) <= Self.ttl else { return nil }
        return entry.url
    }

    public func put(_ tag: String, url: String, now: Date = Date()) {
        guard !url.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        if entries.count > 200 { entries.removeAll() }
        entries[tag] = Entry(url: url, at: now)
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll()
    }
}
