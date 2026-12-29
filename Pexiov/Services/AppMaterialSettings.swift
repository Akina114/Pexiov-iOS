import SwiftUI
import PexiovCore

/// 应用材质质量档（柔光 / 液态 / 清透磨砂 / 无材质），对应原版 `ui/glass/AppMaterialSettings.kt`。
/// 四档都可用（iOS 上模糊与 Metal 着色均可用）；level 字符串持久化（best / liquid / balanced / none）。
@MainActor
final class AppMaterialSettings: ObservableObject {
    static let shared = AppMaterialSettings()

    static let best = "best"
    static let liquid = "liquid"
    static let balanced = "balanced"
    static let none = "none"

    enum Tier {
        case soft, liquid, frosted, none
    }

    private let defaults = UserDefaults.standard

    /// 当前档位（固定为柔光观感；Dock 单独使用 iOS 26 原生 Liquid Glass）。
    @Published private(set) var level: String = best

    private init() {
        load()
    }

    static var allEntries: [(key: String, label: String)] {
        [
            (best, L10n.settingsSoftGlass),
            (liquid, L10n.settingsLiquidGlass),
            (balanced, L10n.settingsClearFrosted),
            (none, L10n.settingsNone),
        ]
    }

    static func labelOf(_ level: String) -> String {
        allEntries.first(where: { $0.key == level })?.label ?? L10n.settingsSoftGlass
    }

    func entries() -> [(key: String, label: String)] { Self.allEntries }

    var tier: Tier {
        switch level {
        case Self.liquid: return .liquid
        case Self.balanced: return .frosted
        case Self.none: return .none
        default: return .soft
        }
    }

    var isBestTier: Bool { level == Self.best }
    var isLiquidTier: Bool { level == Self.liquid }
    var isNoneTier: Bool { level == Self.none }
    var glassEffectsEnabled: Bool { level != Self.none }

    /// 分段胶囊的玻璃权重：液态 1 / 柔光 0.9 / 磨砂 0.6 / 无材质 0。
    var segmentedGlassAlpha: Double {
        switch level {
        case Self.liquid: return 1
        case Self.best: return 0.9
        case Self.balanced: return 0.6
        case Self.none: return 0
        default: return 1
        }
    }

    /// 玻璃件采样模糊半径（dp）。
    var glassBlurDp: Double {
        switch tier {
        case .soft: return 8
        case .liquid: return 6
        case .frosted: return 14
        case .none: return 0
        }
    }

    /// 玻璃底色 alpha（无材质档改实色）。
    func glassSurfaceAlpha(milledAlpha: Double, isLight: Bool) -> Double {
        switch tier {
        case .none: return 1
        case .liquid: return 0.30
        case .soft: return max(0.62, milledAlpha)
        case .frosted: return max(0.82, milledAlpha)
        }
    }

    /// 无材质档玻璃面实色化。
    func solidSurfaceAlpha(base: Double) -> Double {
        level == Self.none ? 1 : base
    }

    /// 卡片表面白膜：液态档再降一档以透出折射位移（降 0.04）。
    func cardSurfaceAlpha(base: Double) -> Double {
        isLiquidTier ? max(0, base - 0.04) : base
    }

    /// 启动时从偏好载入全局状态。
    /// 四档材质选择与渐进模糊样式选择均已取消：统一使用柔光玻璃观感（Dock 单独走 iOS 26 原生 Liquid Glass），并清掉旧版落盘的键。
    func load() {
        defaults.removeObject(forKey: PrefsKeys.appMaterial)
        defaults.removeObject(forKey: PrefsKeys.legacyMaterialLevel)
        defaults.removeObject(forKey: "true_progressive_blur")
        level = Self.best
    }

    /// 写盘 + 生效（设置页调用）。
    func persistAndApply(_ value: String) {
        apply(value)
        defaults.set(level, forKey: PrefsKeys.appMaterial)
    }

    func apply(_ value: String) {
        level = normalize(value)
    }

    private func normalize(_ value: String) -> String {
        switch value {
        case Self.best, Self.liquid, Self.balanced, Self.none: return value
        default: return Self.best
        }
    }
}
