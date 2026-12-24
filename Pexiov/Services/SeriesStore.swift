import Foundation
import PexiovCore

extension SeriesFilter {
    /// 当前显示设置 + 本地屏蔽组合出的过滤口径。
    @MainActor
    static var current: SeriesFilter {
        SeriesFilter(
            mature: SettingsStore.shared.r18Enabled,
            explicit: SettingsStore.shared.r18gEnabled,
            ai: SettingsStore.shared.showAi,
            rules: MuteStore.shared.rules
        )
    }
}

/// 追更记录与更新检查（对应原版 `data/SeriesStore.kt`）：
/// 阅读进度按作品记录；本地持久化损坏时不覆盖原记录；登录失效 / 限流时停止逐项检查。
@MainActor
final class SeriesStore: ObservableObject {
    static let shared = SeriesStore()

    @Published private(set) var entries: [String: SeriesEntry] = [:]
    @Published private(set) var busy = false
    @Published private(set) var issues: [String: String] = [:]
    @Published private(set) var storageFailed = false

    private let defaults = UserDefaults.standard
    private var ready = false

    private init() {
        initStorage()
    }

    private func initStorage() {
        if ready { return }
        if let raw = defaults.string(forKey: PrefsKeys.seriesEntries) {
            do {
                entries = try SeriesLibrary.decode(raw)
                ready = true
                storageFailed = false
            } catch {
                storageFailed = true
            }
        } else {
            ready = true
            storageFailed = false
        }
    }

    func retryStorage() {
        if ready {
            persist(entries)
        } else {
            initStorage()
        }
    }

    var currentOwner: Int64 {
        let auth = AuthManager.shared
        return auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
    }

    func entry(owner: Int64? = nil, ref: SeriesRef) -> SeriesEntry? {
        let account = owner ?? currentOwner
        return entries["\(account)/\(ref.key)"]
    }

    private func persist(_ value: [String: SeriesEntry]) {
        guard ready else { return }
        defaults.set(SeriesLibrary.encode(Array(value.values)), forKey: PrefsKeys.seriesEntries)
    }

    private func report(_ key: String, error: Error? = nil) {
        if let error {
            issues[key] = seriesError(error)
        } else if issues[key] != nil {
            issues.removeValue(forKey: key)
        }
    }

    private func update(account: Int64, ref: SeriesRef, change: (SeriesEntry) -> SeriesEntry) {
        guard ready, ref.id > 0, account > 0, account == currentOwner else { return }
        let key = "\(account)/\(ref.key)"
        let old = entries[key] ?? SeriesEntry(owner: account, ref: ref)
        let next = change(old)
        if next == old { return }
        var updated = entries
        updated.removeValue(forKey: key)
        if next.followed || !next.read.isEmpty {
            updated[key] = next
        }
        // 未追更的阅读足迹只保留最近 200 个系列，已追更的进度不淘汰。
        let historyKeys = updated.values.filter { !$0.followed && $0.owner == account }.map(\.key)
        if historyKeys.count > 200 {
            for doomed in historyKeys.prefix(historyKeys.count - 200) {
                updated.removeValue(forKey: doomed)
            }
        }
        entries = updated
        persist(updated)
    }

    func markRead(ref: SeriesRef, workId: Int64) {
        update(account: currentOwner, ref: ref) { $0.mark(workId) }
    }

    func follow(account: Int64, page: SeriesPage) {
        update(account: account, ref: page.ref) { entry in
            self.report(entry.key)
            guard var refreshed = entry.refresh(page) else { return entry }
            refreshed.followedAt = Int64(Date().timeIntervalSince1970 * 1000)
            return refreshed
        }
    }

    func unfollow(account: Int64, ref: SeriesRef) {
        update(account: account, ref: ref) { entry in
            self.report(entry.key)
            return entry.unfollow()
        }
    }

    /// 始终合并到当前进度。检查过程中取消的系列不会重新上架。
    func refresh(account: Int64, page: SeriesPage) {
        update(account: account, ref: page.ref) { entry in
            if page.latestResolved { self.report(entry.key) }
            guard entry.followed else { return entry }
            return entry.refresh(page) ?? entry
        }
    }

    /// 手动与后台共用。小说缺最新篇时才翻页，失败时保留该系列的原快照。
    /// 返回本次检查是否有效完成：未被取消且至少有一项成功刷新。
    /// 供后台刷新判断是否可以推进冷却时间戳，避免断网 / 失效登录空耗窗口。
    @discardableResult
    func checkUpdates() async -> Bool {
        let account = currentOwner
        guard account > 0, !busy else { return false }
        busy = true
        defer { busy = false }
        let filter = SeriesFilter.current
        let shelf = SeriesLibrary.shelf(items: Array(entries.values), owner: account, filter: filter)
        var stopped: Error?
        var succeeded = 0
        var cancelled = false
        for item in shelf {
            if Task.isCancelled {
                cancelled = true
                break
            }
            guard isActive(item, account: account, filter: filter) else { continue }
            if let stopped {
                report(item.key, error: stopped)
                continue
            }
            do {
                var page = try await SeriesService.shared.load(
                    account: account,
                    ref: item.ref,
                    filter: filter,
                    cursor: nil
                )
                if !page.latestResolved {
                    page = try await SeriesService.shared.resolveLatest(account: account, page: page, filter: filter)
                }
                if isActive(item, account: account, filter: filter) {
                    refresh(account: account, page: page)
                }
                succeeded += 1
            } catch is CancellationError {
                cancelled = true
                break
            } catch {
                if isActive(item, account: account, filter: filter) {
                    report(item.key, error: error)
                }
                if isStopError(error) { stopped = error }
            }
        }
        return !cancelled && !Task.isCancelled && succeeded > 0
    }

    private func isActive(_ item: SeriesEntry, account: Int64, filter: SeriesFilter) -> Bool {
        account == currentOwner
            && filter == SeriesFilter.current
            && entries[item.key]?.followedAt == item.followedAt
    }

    private func isStopError(_ error: Error) -> Bool {
        if let series = error as? SeriesError, series == .loginRequired { return true }
        if let pixiv = error as? PixivError, case .http(let code) = pixiv, code == 401 || code == 429 {
            return true
        }
        return false
    }
}
