import Foundation
import Network

/// 后台检查前的网络判断：只关心是否在线与当前是否 Wi-Fi。
final class NetworkMonitor: @unchecked Sendable {
    static let shared = NetworkMonitor()

    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var online = false
    private var wifi = false

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.lock.lock()
            self.online = path.status == .satisfied
            self.wifi = path.status == .satisfied && path.usesInterfaceType(.wifi)
            self.lock.unlock()
        }
        monitor.start(queue: DispatchQueue(label: "com.nexio.pixiv.network"))
    }

    var isOnline: Bool {
        lock.lock()
        defer { lock.unlock() }
        return online
    }

    var isWifi: Bool {
        lock.lock()
        defer { lock.unlock() }
        return wifi
    }
}
