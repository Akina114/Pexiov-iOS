import Foundation
import PexiovCore
import UIKit
import UserNotifications

/// 本地通知统一入口（系统权限、立即投递、前台展示、点击跳转）。
final class AppNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = AppNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    /// 点击通知：按 userInfo 里的 route / payload 在应用内跳转或打开链接。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let route = info[AppNotifier.routeKey] as? String
        let payload = info[AppNotifier.payloadKey] as? String
        completionHandler()
        guard let route else { return }
        Task { @MainActor in
            AppNotifier.handle(route: route, payload: payload)
        }
    }
}

enum AppNotifier {
    /// 点击路由在 `content.userInfo` 里的键：与 BackgroundRefreshManager / DownloadQueue 投放时约定。
    static let routeKey = "route"
    static let payloadKey = "payload"

    static func setup() {
        UNUserNotificationCenter.current().delegate = AppNotificationDelegate.shared
    }

    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func post(
        id: String,
        title: String,
        body: String,
        route: String? = nil,
        payload: String? = nil
    ) async {
        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if let route { content.userInfo[routeKey] = route }
        if let payload { content.userInfo[payloadKey] = payload }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        )
    }

    /// 点击通知后的跳转（对应原版 PendingIntent）：
    /// - `downloads` → 下载队列
    /// - `series` → payload 为系列 key（`n123` / `m123`），否则回追更架
    /// - `artwork` → payload 为作品 id，应用内打开详情，失败退回浏览器
    /// - `link` → payload 为外部链接（特辑 / 发布页）
    @MainActor
    static func handle(route: String, payload: String?) {
        let router = AppRouter.shared
        switch route {
        case "downloads":
            if router.path.last != .downloads {
                router.push(.downloads)
            }
        case "series":
            if let payload, let ref = seriesRefFromLink("pexiov://series/\(payload)") {
                router.push(.series(ref))
            } else {
                router.push(.seriesShelf)
            }
        case "artwork":
            guard let payload, let id = Int64(payload), id > 0 else { return }
            Task {
                if let illust = await PixivRepository.shared.illustDetail(id: id) {
                    router.pushDetail(illust)
                } else if let url = URL(string: "https://www.pixiv.net/artworks/\(id)") {
                    await UIApplication.shared.open(url)
                }
            }
        case "link":
            guard let payload, let url = URL(string: payload),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "https" || scheme == "http" else { return }
            UIApplication.shared.open(url)
        default:
            break
        }
    }
}
