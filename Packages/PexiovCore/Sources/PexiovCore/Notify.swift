import Foundation

/// 通知管理开关与后台检查策略（对应原版 `data/NotifySettings.kt` / `FollowNotify.kt` 的纯逻辑部分）。
public struct NotifyPreferences: Equatable, Sendable {
    public var followArtists: Bool
    public var seriesUpdates: Bool
    public var pixivisionUpdates: Bool
    public var downloadNotify: Bool
    public var appUpdates: Bool
    public var wifiOnly: Bool
    public var quietHours: Bool
    public var intervalMinutes: Int

    public static let intervalOptions = [30, 60, 120, 240]
    public static let defaultInterval = 120

    public init(
        followArtists: Bool = false,
        seriesUpdates: Bool = false,
        pixivisionUpdates: Bool = false,
        downloadNotify: Bool = true,
        appUpdates: Bool = false,
        wifiOnly: Bool = false,
        quietHours: Bool = false,
        intervalMinutes: Int = defaultInterval
    ) {
        self.followArtists = followArtists
        self.seriesUpdates = seriesUpdates
        self.pixivisionUpdates = pixivisionUpdates
        self.downloadNotify = downloadNotify
        self.appUpdates = appUpdates
        self.wifiOnly = wifiOnly
        self.quietHours = quietHours
        self.intervalMinutes = Self.normalizeInterval(intervalMinutes)
    }

    public static func normalizeInterval(_ minutes: Int) -> Int {
        intervalOptions.contains(minutes) ? minutes : defaultInterval
    }

    /// 至少开着一个后台检查项才排定时任务。
    public var backgroundEnabled: Bool {
        followArtists || seriesUpdates || pixivisionUpdates || appUpdates
    }

    /// 夜间静默时段：23:00–07:00（跨零点）。
    public static func inQuietWindow(minuteOfDay: Int) -> Bool {
        let normalized = ((minuteOfDay % 1440) + 1440) % 1440
        return normalized >= 23 * 60 || normalized < 7 * 60
    }

    public func isQuietNow(minuteOfDay: Int) -> Bool {
        quietHours && Self.inQuietWindow(minuteOfDay: minuteOfDay)
    }
}
