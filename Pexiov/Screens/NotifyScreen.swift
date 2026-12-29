import SwiftUI
import UIKit
import PexiovCore

/// 通知管理（对应原版 `NotifyScreen.kt`）：
/// 来自 pixiv / 来自本应用 / 后台省电策略 / 后台检查频率 / 权限提示。
@MainActor
struct NotifyScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var notify = NotifySettingsStore.shared
    @ObservedObject private var auth = AuthManager.shared
    @State private var scrollOffset: CGFloat = 0

    private let intervals: [(minutes: Int, label: String)] = [
        (30, L10n.notifyEvery30Minutes),
        (60, L10n.notifyEveryHour),
        (120, L10n.notifyEvery2HoursRecommended),
        (240, L10n.notifyEvery4Hours),
    ]

    private var permissionGranted: Bool {
        notify.authorizationStatus == .authorized || notify.authorizationStatus == .provisional
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    ScrollOffsetReporter()
                    pixivGroup
                    appGroup
                    batteryGroup
                    intervalGroup
                    Text(L10n.notifyLongerIntervalsSaveMoreBattery)
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                    if !permissionGranted {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L10n.notifyNotificationPermissionIsOffEnable)
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .fixedSize(horizontal: false, vertical: true)
                            FlatTextButton(text: L10n.notifyOpenSettings) {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    openURL(url)
                                }
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: L10n.notifyNotifications,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task {
            await notify.loadAuthorization()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await notify.loadAuthorization() }
            }
        }
    }

    @ViewBuilder
    private var pixivGroup: some View {
        SettingsGroup(title: L10n.notifyFromPixiv) {
            SwitchRow(
                title: L10n.notifyNewWorksFromFollowedArtists2,
                summary: auth.isLoggedIn
                    ? L10n.notifyGetNotifiedWhenAnArtist
                    : L10n.notifyLogInFirstAndI,
                isOn: Binding(
                    get: { notify.followArtists },
                    set: { notify.setFollowArtists($0) }
                ),
                enabled: auth.isLoggedIn
            )
            .preferenceClip(.first)

            SwitchRow(
                title: L10n.notifySeriesUpdates,
                summary: auth.isLoggedIn
                    ? L10n.notifyGetNotifiedWhenASeries
                    : L10n.notifyLogInFirstAndI,
                isOn: Binding(
                    get: { notify.seriesUpdates },
                    set: { notify.setSeriesUpdates($0) }
                ),
                enabled: auth.isLoggedIn
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: L10n.notifyNewPixivisionFeatures2,
                summary: L10n.notifyGetNotifiedWhenTheApp,
                isOn: Binding(
                    get: { notify.pixivisionUpdates },
                    set: { notify.setPixivisionUpdates($0) }
                )
            )
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var appGroup: some View {
        SettingsGroup(title: L10n.notifyFromThisApp) {
            SwitchRow(
                title: L10n.notifyDownloadNotifications,
                summary: L10n.notifyNotifyWhenTheDownloadQueue,
                isOn: Binding(
                    get: { notify.downloadNotify },
                    set: { notify.setDownloadNotify($0) }
                )
            )
            .preferenceClip(.first)

            SwitchRow(
                title: L10n.notifyUpdateNotifications,
                summary: L10n.notifyCheckInTheBackgroundAnd,
                isOn: Binding(
                    get: { notify.appUpdates },
                    set: { notify.setAppUpdates($0) }
                )
            )
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var batteryGroup: some View {
        SettingsGroup(title: L10n.notifyBackgroundBatterySaving) {
            SwitchRow(
                title: L10n.notifyOnlyCheckOnWiFi,
                summary: L10n.notifySkipBackgroundPollingOnMobile,
                isOn: Binding(
                    get: { notify.wifiOnly },
                    set: { notify.setWifiOnly($0) }
                )
            )
            .preferenceClip(.first)

            SwitchRow(
                title: L10n.notifyQuietHours230007,
                summary: L10n.notifyPauseBackgroundChecksAndNotifications,
                isOn: Binding(
                    get: { notify.quietHours },
                    set: { notify.setQuietHours($0) }
                )
            )
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var intervalGroup: some View {
        SettingsGroup(title: L10n.notifyBackgroundCheckFrequency) {
            ForEach(Array(intervals.enumerated()), id: \.offset) { index, option in
                let selected = notify.intervalMinutes == option.minutes
                Button {
                    Haptics.shared.impact(.light)
                    notify.setIntervalMinutes(option.minutes)
                } label: {
                    HStack(spacing: 12) {
                        Text(option.label)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(colors.onSurface)
                        Spacer(minLength: 0)
                        ZStack {
                            Circle()
                                .stroke(selected ? colors.primary : colors.outline, lineWidth: 2)
                                .frame(width: 22, height: 22)
                            if selected {
                                Circle()
                                    .fill(colors.primary)
                                    .frame(width: 10, height: 10)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .preferenceClip(position(index: index, count: intervals.count))
            }
        }
    }

    private func position(index: Int, count: Int) -> RowPosition {
        if count <= 1 { return .single }
        if index == 0 { return .first }
        if index == count - 1 { return .last }
        return .middle
    }
}
