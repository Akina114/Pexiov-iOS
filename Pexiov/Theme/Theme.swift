import SwiftUI
import PexiovCore

// MARK: - 颜色工具

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }

    /// 0xRRGGBBAA
    init(rgba: UInt32) {
        let r = Double((rgba >> 24) & 0xFF) / 255
        let g = Double((rgba >> 16) & 0xFF) / 255
        let b = Double((rgba >> 8) & 0xFF) / 255
        let a = Double(rgba & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

// MARK: - 语板（ui/theme/Theme.kt 的 iOS 映射）

struct PexiovPalette: Equatable {
    var primary: Color
    var onPrimary: Color
    var primaryContainer: Color
    var onPrimaryContainer: Color
    var background: Color
    var onBackground: Color
    var surface: Color
    var onSurface: Color
    var surfaceVariant: Color
    var onSurfaceVariant: Color
    var outline: Color
    var dividerLine: Color
    var secondary: Color
    var onSecondary: Color
    var secondaryVariant: Color
    var onSecondaryVariant: Color
    var secondaryContainer: Color
    var onSecondaryContainer: Color
    var tertiaryContainer: Color
    var onTertiaryContainer: Color
    var onSurfaceSecondary: Color
    var surfaceContainer: Color
    var surfaceContainerHigh: Color
    var surfaceContainerHighest: Color
    var onSurfaceContainer: Color
    var onSurfaceContainerHigh: Color
    var onSurfaceContainerHighest: Color
    var error: Color
    /// 卡片 / 面板实色底（NexioUI Card 口径）。
    var card: Color
    /// 页面底色（主页与二级页 surface）。
    var pageBackground: Color

    static let light = PexiovPalette(
        primary: Color(hex: 0x4D7BF2),
        onPrimary: Color(hex: 0xFFFFFF),
        primaryContainer: Color(hex: 0xDCE6FF),
        onPrimaryContainer: Color(hex: 0x17356F),
        background: Color(hex: 0xF5F4F8),
        onBackground: Color(hex: 0x1B1B1F),
        surface: Color(hex: 0xF5F4F8),
        onSurface: Color(hex: 0x1B1B1F),
        surfaceVariant: Color(hex: 0xE8E7EE),
        onSurfaceVariant: Color(hex: 0x6E6E77),
        outline: Color(hex: 0x8A8A93),
        dividerLine: Color(hex: 0xDDDCE5),
        secondary: Color(hex: 0x5B5D72),
        onSecondary: Color(hex: 0xFFFFFF),
        secondaryVariant: Color(hex: 0x5B5D72),
        onSecondaryVariant: Color(hex: 0x6E6E77),
        secondaryContainer: Color(hex: 0xE2E1EA),
        onSecondaryContainer: Color(hex: 0x3A3B45),
        tertiaryContainer: Color(hex: 0xE6E1F7),
        onTertiaryContainer: Color(hex: 0x3B2E63),
        onSurfaceSecondary: Color(hex: 0x6E6E77),
        surfaceContainer: Color(hex: 0xEFEEF4),
        surfaceContainerHigh: Color(hex: 0xE9E8EF),
        surfaceContainerHighest: Color(hex: 0xE3E2E9),
        onSurfaceContainer: Color(hex: 0x1B1B1F),
        onSurfaceContainerHigh: Color(hex: 0x1B1B1F),
        onSurfaceContainerHighest: Color(hex: 0x1B1B1F),
        error: Color(hex: 0xC63B3B),
        card: Color(hex: 0xFFFFFF),
        pageBackground: Color(hex: 0xF5F4F8)
    )

    static let dark = PexiovPalette(
        primary: Color(hex: 0x7EA2FF),
        onPrimary: Color(hex: 0x0B1B3F),
        primaryContainer: Color(hex: 0x2B4079),
        onPrimaryContainer: Color(hex: 0xD7E3FF),
        background: Color(hex: 0x101014),
        onBackground: Color(hex: 0xEDEDF2),
        surface: Color(hex: 0x121216),
        onSurface: Color(hex: 0xEDEDF2),
        surfaceVariant: Color(hex: 0x2A2A31),
        onSurfaceVariant: Color(hex: 0xA3A3AD),
        outline: Color(hex: 0x8B8B96),
        dividerLine: Color(hex: 0x34343C),
        secondary: Color(hex: 0xB4B6C8),
        onSecondary: Color(hex: 0x1A1B25),
        secondaryVariant: Color(hex: 0xB4B6C8),
        onSecondaryVariant: Color(hex: 0xA3A3AD),
        secondaryContainer: Color(hex: 0x2C2C35),
        onSecondaryContainer: Color(hex: 0xDCDCE6),
        tertiaryContainer: Color(hex: 0x3A3158),
        onTertiaryContainer: Color(hex: 0xE3DCFF),
        onSurfaceSecondary: Color(hex: 0xA3A3AD),
        surfaceContainer: Color(hex: 0x1B1B21),
        surfaceContainerHigh: Color(hex: 0x23232A),
        surfaceContainerHighest: Color(hex: 0x2B2B33),
        onSurfaceContainer: Color(hex: 0xEDEDF2),
        onSurfaceContainerHigh: Color(hex: 0xEDEDF2),
        onSurfaceContainerHighest: Color(hex: 0xEDEDF2),
        error: Color(hex: 0xFF8A8A),
        card: Color(hex: 0x1D1D23),
        pageBackground: Color(hex: 0x101014)
    )

    /// 浅色 / 深色语板（由设置里的「深色主题」开关决定）。
    static func resolve(isDark: Bool) -> PexiovPalette {
        isDark ? dark : light
    }
}

// MARK: - 文本样式（NexioTheme.textStyles 口径）

enum NexioTextStyle {
    case title1, title2, headline1, headline2, body1, body2, footnote1, footnote2

    var fontSize: CGFloat {
        switch self {
        case .title1: return 26
        case .title2: return 22
        case .headline1: return 20
        case .headline2: return 17
        case .body1: return 15
        case .body2: return 14
        case .footnote1: return 12
        case .footnote2: return 10.5
        }
    }

    var fontWeight: Font.Weight {
        switch self {
        case .title1, .title2: return .bold
        case .headline1, .headline2: return .semibold
        case .body1, .body2: return .regular
        case .footnote1, .footnote2: return .regular
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .title1: return 32
        case .title2: return 28
        case .headline1: return 26
        case .headline2: return 24
        case .body1: return 22
        case .body2: return 20
        case .footnote1: return 17
        case .footnote2: return 15
        }
    }
}

@MainActor
struct NexioText: View {
    let text: String
    var style: NexioTextStyle = .body1
    var fontSize: CGFloat? = nil
    var fontWeight: Font.Weight? = nil
    var color: Color? = nil
    var lineHeight: CGFloat? = nil
    var maxLines: Int? = nil
    var alignment: TextAlignment = .leading

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        let size = fontSize ?? style.fontSize
        let lh = lineHeight ?? style.lineHeight
        Text(text)
            .font(.system(size: size, weight: fontWeight ?? style.fontWeight))
            .foregroundStyle(color ?? colors.onSurface)
            .lineSpacing(max(0, lh - size * 1.18))
            .lineLimit(maxLines)
            .truncationMode(.tail)
            .multilineTextAlignment(alignment)
    }
}

// MARK: - 布局度量（安全区 / 宽屏判定）

struct PexiovMetrics: Equatable {
    var safeTop: CGFloat = 0
    var safeBottom: CGFloat = 0
    var width: CGFloat = 390
    var height: CGFloat = 700
    /// 平板宽屏下内容区左侧避让（左侧导航栏总宽）。
    var leadingInset: CGFloat = 0
    var isWide: Bool = false
    var isPortrait: Bool = true

    var contentWidth: CGFloat { max(1, width - leadingInset) }

    func withLeadingInset(_ inset: CGFloat) -> PexiovMetrics {
        var copy = self
        copy.leadingInset = inset
        return copy
    }
}

private struct PexiovMetricsKey: EnvironmentKey {
    static let defaultValue = PexiovMetrics()
}

private struct PexiovColorsKey: EnvironmentKey {
    static let defaultValue = PexiovPalette.light
}

private struct PexiovIsDarkKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var pexMetrics: PexiovMetrics {
        get { self[PexiovMetricsKey.self] }
        set { self[PexiovMetricsKey.self] = newValue }
    }

    var pexiovColors: PexiovPalette {
        get { self[PexiovColorsKey.self] }
        set { self[PexiovColorsKey.self] = newValue }
    }

    var pexiovIsDark: Bool {
        get { self[PexiovIsDarkKey.self] }
        set { self[PexiovIsDarkKey.self] = newValue }
    }
}

// MARK: - 共用尺寸常量

enum PexiovLayout {
    /// 底栏高度。
    static let bottomBarHeight: CGFloat = 56
    /// 底栏与安全区底边的间隙。
    static let bottomBarBottomGap: CGFloat = 8
    /// 液态底栏每格占屏宽的比例（Nexio 同款：0.21 × 格数，整条居中悬浮）。
    static let bottomBarTabWidthFraction: CGFloat = 0.21
    /// 液态底栏胶囊整条占屏宽的比例（对齐原版 PillWidthFraction：5 格时每格自动收窄）。
    static let bottomBarPillWidthFraction: CGFloat = 0.84
    /// 主页折叠顶栏大标题区总高（不含状态栏）。
    static let mainTopBarHeight: CGFloat = 120
    /// 二级页标准顶栏高度（不含状态栏）。
    static let collapsedTopBarHeight: CGFloat = 56
    /// 二级页展开态大标题额外占位。
    static let detailLargeTitleHeight: CGFloat = 56
    /// 主页内容顶部留白（不含状态栏）。
    static let mainContentTopPadding: CGFloat = 120
    /// 列表项底部留白：底栏占位（高度 + 间隙 + 安全区）+ 卡片与底栏之间的间隙。
    /// 自绘分页铺满整屏（ScrollView 没有自动安全区 inset），这里需要把 safeBottom 算进来。
    static func bottomBarContentPadding(safeBottom: CGFloat, hasBottomBar: Bool = true) -> CGFloat {
        hasBottomBar ? bottomBarHeight + bottomBarBottomGap + safeBottom + 12 : safeBottom + 12
    }
}

// MARK: - 小工具

/// 1.2万 / 1.2k 这类紧凑数字（与 Android 原版 formatCount 一致；按当前界面语言选单位）。
func formatCount(_ value: Int) -> String {
    if value >= 10000 {
        switch LanguageSettings.shared.resolvedScript {
        case .en:
            if value >= 1_000_000 {
                return String(format: "%.1fM", Double(value) / 1_000_000.0)
            }
            return String(format: "%.1fK", Double(value) / 1000.0)
        case .hant:
            return String(format: "%.1f萬", Double(value) / 10000.0)
        default:
            return String(format: "%.1f万", Double(value) / 10000.0)
        }
    }
    if value >= 1000 {
        return String(format: "%.1fk", Double(value) / 1000.0)
    }
    return String(value)
}

extension Result {
    var failureError: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}


/// 应用版本信息：营销版本为独立 SemVer，构建号为日期递增格式。
enum AppInfo {
    static var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.0"
    }

    static var build: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "0"
    }
}

/// 主页四个 tab 的内容顶部 / 底部留白（安全区坐标空间内）。
@MainActor
func mainTopPadding(_ metrics: PexiovMetrics) -> CGFloat {
    // 自绘分页铺满整屏，ScrollView 不再自动带状态栏 inset，顶部留白要自己加上 safeTop。
    metrics.isWide ? 68 : metrics.safeTop + PexiovLayout.mainContentTopPadding
}

@MainActor
func mainBottomPadding(_ metrics: PexiovMetrics) -> CGFloat {
    PexiovLayout.bottomBarContentPadding(safeBottom: metrics.safeBottom, hasBottomBar: !metrics.isWide)
}
