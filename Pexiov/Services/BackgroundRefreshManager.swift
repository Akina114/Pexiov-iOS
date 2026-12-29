import BackgroundTasks
import Foundation
import PexiovCore

/// 后台提醒的总调度（对应原版 `data/FollowNotify.kt`）：
/// iOS 用 BGAppRefreshTask 按系统弹性窗口唤醒，一次唤醒按开关和冷却期分头检查；
/// 夜间静默与仅 Wi-Fi 在这里统一拦截；本地比对已见 ID，避免重复提醒。
@MainActor
final class BackgroundRefreshManager {
    static let shared = BackgroundRefreshManager()
    static let identifier = "com.nexio.pixiv.ios.refresh"

    private var registered = false
    private let defaults = UserDefaults.standard

    private init() {}

    func register() {
        guard !registered else { return }
        registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.identifier, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor in
                await Self.shared.handle(refresh)
            }
        }
    }

    func scheduleNextIfNeeded() {
        let store = NotifySettingsStore.shared
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.identifier)
        guard store.backgroundEnabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.identifier)
        request.earliestBeginDate = Date().addingTimeInterval(Double(store.intervalMinutes) * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            AppLog.background.warning("BGTaskScheduler submit failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func handle(_ task: BGAppRefreshTask) async {
        scheduleNextIfNeeded()
        let state = RefreshCompletionState()
        let work = Task { @MainActor in await self.runChecks() }
        task.expirationHandler = {
            work.cancel()
            state.complete(task, success: false)
        }
        let success = await work.value
        state.complete(task, success: success)
    }

    private func runChecks() async -> Bool {
        let store = NotifySettingsStore.shared
        guard store.backgroundEnabled else { return true }
        guard !store.isQuietNow else { return true }
        guard !store.isWifiOnlyBlocked else { return true }
        await store.loadAuthorization()
        let auth = store.authorizationStatus
        guard auth == .authorized || auth == .provisional else { return true }
        if store.prefs.followArtists { await checkFollow() }
        if store.prefs.seriesUpdates { await checkSeries() }
        if store.prefs.pixivisionUpdates { await checkPixivision() }
        if store.prefs.appUpdates { await checkUpdate() }
        return true
    }

    // MARK: - 关注画师新作

    private func checkFollow() async {
        let auth = AuthManager.shared
        guard auth.isLoggedIn, auth.userId > 0 else { return }
        let page: FeedPage
        do {
            page = try await FollowService.shared.feed(account: auth.userId, offset: 0)
        } catch {
            AppLog.background.warning("follow refresh failed: \(String(describing: error), privacy: .public)")
            return
        }
        guard !Task.isCancelled else { return }
        let works = page.entries.map(\.work).filter { ContentFilter.visible($0) }
        guard !works.isEmpty else {
            defaults.set(Date().timeIntervalSince1970, forKey: PrefsKeys.followLastCheck)
            return
        }
        let seen = Set(defaults.stringArray(forKey: PrefsKeys.followSeenWorks) ?? [])
        let fresh = works.filter { !seen.contains(String($0.id)) }
        let baselineOnly = seen.isEmpty
        let merged = Array((fresh.map { String($0.id) } + Array(seen)).prefix(300))
        defaults.set(merged, forKey: PrefsKeys.followSeenWorks)
        defaults.set(Date().timeIntervalSince1970, forKey: PrefsKeys.followLastCheck)
        guard !baselineOnly, !fresh.isEmpty else { return }
        let first = fresh[0]
        let title = fresh.count == 1 ? L10n.notifyNewWorksFrom(String(describing: first.userName)) : L10n.notifyNewWorksFromFollowedArtists(fresh.count)
        let detail = fresh.prefix(5).map { L10n.notifyLabel($0.userName, $0.title) }.joined(separator: "\n")
        await AppNotifier.post(id: "follow-new", title: title, body: detail, route: "artwork", payload: String(first.id))
    }

    // MARK: - 追更连载

    private func checkSeries() async {
        guard !Task.isCancelled, isDue(key: PrefsKeys.seriesLastCheck, cooldown: 60 * 60) else { return }
        let auth = AuthManager.shared
        guard auth.isLoggedIn, auth.userId > 0 else { return }
        let store = SeriesStore.shared
        let owner = store.currentOwner
        guard owner > 0 else { return }
        let filter = SeriesFilter.current
        let shelf = SeriesLibrary.shelf(items: Array(store.entries.values), owner: owner, filter: filter)
        guard !shelf.isEmpty else { return }
        var before: [String: Int64] = [:]
        for item in shelf {
            if let latest = item.latest { before[item.key] = latest.id }
        }
        let completed = await store.checkUpdates()
        guard completed, !Task.isCancelled else { return }
        markChecked(PrefsKeys.seriesLastCheck)
        let after = store.entries
        var fresh: [(SeriesEntry, SeriesLatest)] = []
        for item in shelf {
            guard let updated = after[item.key], let latest = updated.latest else { continue }
            if before[item.key] != latest.id {
                fresh.append((updated, latest))
            }
        }
        guard !fresh.isEmpty else { return }
        let first = fresh[0]
        let name = first.0.ref.title.isEmpty ? L10n.notifyFollowedSeries : first.0.ref.title
        let title = fresh.count == 1 ? L10n.notifyUpdated(String(describing: name)) : L10n.notifyFollowedSeriesUpdated(fresh.count)
        let detail = fresh.prefix(5).map { pair in
            let seriesTitle = pair.0.ref.title.isEmpty ? L10n.notifyFollowedSeries : pair.0.ref.title
            return L10n.notifyLabel3(String(describing: seriesTitle), String(describing: pair.1.title))
        }.joined(separator: "\n")
        await AppNotifier.post(id: "series-update", title: title, body: detail, route: "series", payload: first.0.ref.key)
    }

    // MARK: - Pixivision

    private func checkPixivision() async {
        guard !Task.isCancelled, isDue(key: PrefsKeys.pixivisionLastCheck, cooldown: 6 * 60 * 60) else { return }
        let items = await PixivisionService.shared.list(limit: 20)
        guard !Task.isCancelled, !items.isEmpty else { return }
        markChecked(PrefsKeys.pixivisionLastCheck)
        let seen = Set(defaults.stringArray(forKey: PrefsKeys.pixivisionSeen) ?? [])
        let fresh = items.filter { !seen.contains(String($0.id)) }
        let baselineOnly = seen.isEmpty
        let merged = Array((fresh.map { String($0.id) } + Array(seen)).prefix(300))
        defaults.set(merged, forKey: PrefsKeys.pixivisionSeen)
        guard !baselineOnly, !fresh.isEmpty else { return }
        let first = fresh[0]
        let title = fresh.count == 1 ? L10n.notifyLabel2(String(describing: first.title)) : L10n.notifyNewPixivisionFeatures(fresh.count)
        let detail = fresh.prefix(5).map(\.title).joined(separator: "\n")
        await AppNotifier.post(id: "pixivision-update", title: title, body: detail, route: "link", payload: first.url)
    }

    // MARK: - 应用更新

    private func checkUpdate() async {
        guard !Task.isCancelled, isDue(key: PrefsKeys.updateLastCheck, cooldown: 6 * 60 * 60) else { return }
        let release: UpdateChecker.Release?
        do {
            release = try await UpdateChecker.latest()
        } catch {
            AppLog.background.warning("update check failed: \(String(describing: error), privacy: .public)")
            return
        }
        guard !Task.isCancelled else { return }
        markChecked(PrefsKeys.updateLastCheck)
        guard let release else { return }
        if defaults.string(forKey: PrefsKeys.notifiedUpdateVersion) == release.version { return }
        defaults.set(release.version, forKey: PrefsKeys.notifiedUpdateVersion)
        await AppNotifier.post(
            id: "app-update",
            title: L10n.notifyPexiovVIsAvailable(String(describing: release.version)),
            body: L10n.notifyTapToSeeWhatS,
            route: "link",
            payload: release.url
        )
    }

    private func isDue(key: String, cooldown: TimeInterval) -> Bool {
        let last = defaults.double(forKey: key)
        return last <= 0 || Date().timeIntervalSince1970 - last >= cooldown
    }

    private func markChecked(_ key: String) {
        defaults.set(Date().timeIntervalSince1970, forKey: key)
    }
}

private final class RefreshCompletionState: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false

    func complete(_ task: BGAppRefreshTask, success: Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard !completed else { return }
        completed = true
        task.setTaskCompleted(success: success)
    }
}
