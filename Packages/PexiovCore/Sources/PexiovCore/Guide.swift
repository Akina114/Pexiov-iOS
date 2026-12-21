import Foundation

/// 首次引导状态（对应原版 `data/HomeTab.kt` 的 `GuideState`）：
/// 老用户升级不强制走引导；新安装或卸载重装（安装时间变化）重新进入待引导。
public enum GuideState: String, Codable, Hashable, Sendable {
    case pending = "PENDING"
    case complete = "COMPLETE"
    case existing = "EXISTING"

    public static func resolve(stored: String?, hasPriorData: Bool) -> GuideState {
        if stored == GuideState.complete.rawValue { return .complete }
        if stored == GuideState.existing.rawValue { return .existing }
        if stored == nil { return hasPriorData ? .existing : .pending }
        return .pending
    }
}
