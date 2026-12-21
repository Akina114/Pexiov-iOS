import Combine
import Foundation
import UserNotifications
import PexiovCore

/// 通知开关与后台检查策略（对应原版 `data/NotifySettings.kt`）。
@MainActor
final class NotifySettingsStore: ObservableObject {
    static let shared = NotifySettingsStore()

    private let defaults = UserDefaults.standard
    @Published private(set) var prefs: NotifyPreferences
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    private init() {
        prefs = NotifyPreferences(
            followArtists: defaults.bool(forKey: PrefsKeys.followNotify),
            seriesUpdates: defaults.bool(forKey: PrefsKeys.seriesNotify),
            pixivisionUpdates: defaults.bool(forKey: PrefsKeys.pixivisionNotify),
            downloadNotify: defaults.object(forKey: PrefsKeys.downloadNotify) == nil
                ? true
                : defaults.bool(forKey: PrefsKeys.downloadNotify),
            appUpdates: defaults.bool(forKey: PrefsKeys.updateNotify),
            wifiOnly: defaults.bool(forKey: PrefsKeys.notifyWifiOnly),
            quietHours: defaults.bool(forKey: PrefsKeys.notifyQuietHours),
            intervalMinutes: defaults.object(forKey: PrefsKeys.notifyInterval) == nil
                ? NotifyPreferences.defaultInterval
                : defaults.integer(forKey: PrefsKeys.notifyInterval)
        )
    }

    var followArtists: Bool { prefs.followArtists }
    var seriesUpdates: Bool { prefs.seriesUpdates }
    var pixivisionUpdates: Bool { prefs.pixivisionUpdates }
    var downloadNotify: Bool { prefs.downloadNotify }
    var appUpdates: Bool { prefs.appUpdates }
    var wifiOnly: Bool { prefs.wifiOnly }
    var quietHours: Bool { prefs.quietHours }
    var intervalMinutes: Int { prefs.intervalMinutes }
    var backgroundEnabled: Bool { prefs.backgroundEnabled }

    var isQuietNow: Bool {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return prefs.isQuietNow(minuteOfDay: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    var isWifiOnlyBlocked: Bool {
        guard prefs.wifiOnly else { return false }
        return !NetworkMonitor.shared.isWifi
    }

    func loadAuthorization() async {
        authorizationStatus = await AppNotifier.authorizationStatus()
    }

    func requestAuthorizationIfNeeded() async {
        let status = await AppNotifier.authorizationStatus()
        if status == .notDetermined {
            _ = await AppNotifier.requestAuthorization()
        }
        await loadAuthorization()
    }

    func setFollowArtists(_ value: Bool) {
        update { $0.followArtists = value }
        askIfNeeded(value)
    }

    func setSeriesUpdates(_ value: Bool) {
        update { $0.seriesUpdates = value }
        askIfNeeded(value)
    }

    func setPixivisionUpdates(_ value: Bool) {
        update { $0.pixivisionUpdates = value }
        askIfNeeded(value)
    }

    func setDownloadNotify(_ value: Bool) {
        update { $0.downloadNotify = value }
        askIfNeeded(value)
    }

    func setAppUpdates(_ value: Bool) {
        update { $0.appUpdates = value }
        askIfNeeded(value)
    }

    func setWifiOnly(_ value: Bool) {
        update { $0.wifiOnly = value }
    }

    func setQuietHours(_ value: Bool) {
        update { $0.quietHours = value }
    }

    func setIntervalMinutes(_ value: Int) {
        update { $0.intervalMinutes = NotifyPreferences.normalizeInterval(value) }
    }

    private func update(_ change: (inout NotifyPreferences) -> Void) {
        var next = prefs
        change(&next)
        next.intervalMinutes = NotifyPreferences.normalizeInterval(next.intervalMinutes)
        prefs = next
        persist()
    }

    private func persist() {
        defaults.set(prefs.followArtists, forKey: PrefsKeys.followNotify)
        defaults.set(prefs.seriesUpdates, forKey: PrefsKeys.seriesNotify)
        defaults.set(prefs.pixivisionUpdates, forKey: PrefsKeys.pixivisionNotify)
        defaults.set(prefs.downloadNotify, forKey: PrefsKeys.downloadNotify)
        defaults.set(prefs.appUpdates, forKey: PrefsKeys.updateNotify)
        defaults.set(prefs.wifiOnly, forKey: PrefsKeys.notifyWifiOnly)
        defaults.set(prefs.quietHours, forKey: PrefsKeys.notifyQuietHours)
        defaults.set(prefs.intervalMinutes, forKey: PrefsKeys.notifyInterval)
        BackgroundRefreshManager.shared.scheduleNextIfNeeded()
    }

    private func askIfNeeded(_ value: Bool) {
        guard value else { return }
        Task { await self.requestAuthorizationIfNeeded() }
    }
}
