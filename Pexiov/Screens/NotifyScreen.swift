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
        (30, I18n.t("每 30 分钟")),
        (60, I18n.t("每 1 小时")),
        (120, I18n.t("每 2 小时（推荐）")),
        (240, I18n.t("每 4 小时")),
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
                    Text(I18n.t("频率越低越省电；应用会借用系统的弹性维护窗口合并唤醒，特辑与追更按更长的冷却期分开检查喵"))
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                    if !permissionGranted {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(I18n.t("系统通知权限还没开，去系统设置里打开才能收到提醒喵"))
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .fixedSize(horizontal: false, vertical: true)
                            FlatTextButton(text: I18n.t("打开系统设置")) {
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
                title: I18n.t("通知管理"),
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
        SettingsGroup(title: I18n.t("来自 pixiv")) {
            SwitchRow(
                title: I18n.t("追踪列表中的作品已更新"),
                summary: auth.isLoggedIn
                    ? I18n.t("关注作者发布新插画、漫画或小说时发送通知喵")
                    : I18n.t("登录之后才能替你盯着喵"),
                isOn: Binding(
                    get: { notify.followArtists },
                    set: { notify.setFollowArtists($0) }
                ),
                enabled: auth.isLoggedIn
            )
            .preferenceClip(.first)

            SwitchRow(
                title: I18n.t("追更小说/漫画连载更新"),
                summary: auth.isLoggedIn
                    ? I18n.t("追更的小说或漫画连载发布新章节时发送提醒喵")
                    : I18n.t("登录之后才能替你盯着喵"),
                isOn: Binding(
                    get: { notify.seriesUpdates },
                    set: { notify.setSeriesUpdates($0) }
                ),
                enabled: auth.isLoggedIn
            )
            .preferenceClip(.middle)

            SwitchRow(
                title: I18n.t("Pixivision 特辑更新"),
                summary: I18n.t("应用内检测到官方专题特辑更新时发送提醒喵"),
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
        SettingsGroup(title: I18n.t("来自本应用")) {
            SwitchRow(
                title: I18n.t("下载通知"),
                summary: I18n.t("下载队列清空或出现失败时提醒一声喵"),
                isOn: Binding(
                    get: { notify.downloadNotify },
                    set: { notify.setDownloadNotify($0) }
                )
            )
            .preferenceClip(.first)

            SwitchRow(
                title: I18n.t("更新通知"),
                summary: I18n.t("后台定期检查，发现新版本时提醒你喵"),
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
        SettingsGroup(title: I18n.t("后台省电策略")) {
            SwitchRow(
                title: I18n.t("仅在 Wi-Fi 下检查更新"),
                summary: I18n.t("只在连 Wi-Fi 时唤醒后台轮询，省点电量和流量喵"),
                isOn: Binding(
                    get: { notify.wifiOnly },
                    set: { notify.setWifiOnly($0) }
                )
            )
            .preferenceClip(.first)

            SwitchRow(
                title: I18n.t("夜间静默时段（23:00–07:00）"),
                summary: I18n.t("夜里 11 点到早上 7 点不拉取也不响，白天再继续喵"),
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
        SettingsGroup(title: I18n.t("后台检查频率")) {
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
