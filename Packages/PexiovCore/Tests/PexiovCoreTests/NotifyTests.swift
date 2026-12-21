import Testing
@testable import PexiovCore

@Suite struct NotifyTests {

    @Test func normalizeIntervalAndDefaults() {
        #expect(NotifyPreferences().downloadNotify)
        #expect(!NotifyPreferences().followArtists)
        #expect(NotifyPreferences().intervalMinutes == 120)
        #expect(NotifyPreferences.normalizeInterval(30) == 30)
        #expect(NotifyPreferences.normalizeInterval(60) == 60)
        #expect(NotifyPreferences.normalizeInterval(120) == 120)
        #expect(NotifyPreferences.normalizeInterval(240) == 240)
        #expect(NotifyPreferences.normalizeInterval(45) == 120)
        #expect(NotifyPreferences(intervalMinutes: 0).intervalMinutes == 120)
    }

    @Test func backgroundEnabledRequiresOneCheck() {
        #expect(!NotifyPreferences(downloadNotify: true).backgroundEnabled)
        #expect(NotifyPreferences(followArtists: true).backgroundEnabled)
        #expect(NotifyPreferences(seriesUpdates: true).backgroundEnabled)
        #expect(NotifyPreferences(pixivisionUpdates: true).backgroundEnabled)
        #expect(NotifyPreferences(appUpdates: true).backgroundEnabled)
    }

    @Test func quietWindowCrossesMidnight() {
        #expect(!NotifyPreferences.inQuietWindow(minuteOfDay: 22 * 60 + 59))
        #expect(NotifyPreferences.inQuietWindow(minuteOfDay: 23 * 60))
        #expect(NotifyPreferences.inQuietWindow(minuteOfDay: 23 * 60 + 59))
        #expect(NotifyPreferences.inQuietWindow(minuteOfDay: 0))
        #expect(NotifyPreferences.inQuietWindow(minuteOfDay: 6 * 60 + 59))
        #expect(!NotifyPreferences.inQuietWindow(minuteOfDay: 7 * 60))
        #expect(!NotifyPreferences.inQuietWindow(minuteOfDay: 12 * 60))
        #expect(NotifyPreferences(quietHours: false).isQuietNow(minuteOfDay: 23 * 60 + 30) == false)
        #expect(NotifyPreferences(quietHours: true).isQuietNow(minuteOfDay: 23 * 60 + 30))
        #expect(!NotifyPreferences(quietHours: true).isQuietNow(minuteOfDay: 7 * 60))
    }
}
