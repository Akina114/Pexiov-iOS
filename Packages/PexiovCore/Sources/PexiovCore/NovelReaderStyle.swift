import Foundation

/// 阅读器纸面主题。`system` 跟随应用深浅色。
public enum ReaderPaper: String, CaseIterable, Codable, Hashable, Sendable {
    case system
    case paper
    case ivory
    case sage
    case sepia
    case rose
    case sky
    case dark
    case midnight
    case amber

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .system: return L10n.novelFollow
        case .paper: return L10n.novelPaper
        case .ivory: return L10n.novelIvory
        case .sage: return L10n.novelSage
        case .sepia: return L10n.novelParchment
        case .rose: return L10n.novelSakura
        case .sky: return L10n.novelMistBlue
        case .dark: return L10n.novelNight
        case .midnight: return L10n.novelMidnight
        case .amber: return L10n.novelAmber
        }
    }

    public static func fromId(_ id: String?) -> ReaderPaper {
        guard let id, let paper = ReaderPaper(rawValue: id) else { return .system }
        return paper
    }
}

/// 正文字体：系统默认 / 衬线 / 无衬线。
public enum ReaderFont: String, CaseIterable, Codable, Hashable, Sendable {
    case system
    case serif
    case sans

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .system: return L10n.novelSystem
        case .serif: return L10n.novelSerif
        case .sans: return L10n.novelSans
        }
    }

    public static func fromId(_ id: String?) -> ReaderFont {
        guard let id, let font = ReaderFont(rawValue: id) else { return .system }
        return font
    }
}

/// 阅读器排版，全部持久化，下次打开沿用。
public struct ReaderStyle: Codable, Equatable, Hashable, Sendable {
    public var fontSize: Int = 17
    /// 行高倍率：lineHeight = fontSize × 倍率。
    public var lineSpacing: Double = 1.9
    public var weight: Int = 400
    public var font: ReaderFont = .system
    public var paper: ReaderPaper = .system
    /// true = 左右翻页；false = 上下滚动。
    public var paged: Bool = true
    public var horizontalMargin: Int = 22
    public var verticalMargin: Int = 16
    public var paragraphSpacing: Int = 12
    public var indent: Bool = true
    public var showRuby: Bool = true
    public var keepScreenOn: Bool = true

    public static let minFont = 12
    public static let maxFont = 26
    public static let lineSpacings: [Double] = [1.6, 1.9, 2.2]
    public static let paragraphSpacings: [Int] = [6, 12, 20]
    public static let weights: [Int] = [300, 400, 500, 700]
    public static let minHorizontalMargin = 10
    public static let maxHorizontalMargin = 40
    public static let minVerticalMargin = 4
    public static let maxVerticalMargin = 36

    public init() {}

    public var lineHeight: Double { Double(fontSize) * lineSpacing }

    /// 写入偏好前统一收敛，避免旧版本或手改数据把排版弄坏。
    public func sanitized() -> ReaderStyle {
        var copy = self
        copy.fontSize = min(max(fontSize, Self.minFont), Self.maxFont)
        copy.lineSpacing = min(max(lineSpacing, 1.4), 2.6)
        if !Self.weights.contains(copy.weight) { copy.weight = 400 }
        copy.horizontalMargin = min(max(horizontalMargin, Self.minHorizontalMargin), Self.maxHorizontalMargin)
        copy.verticalMargin = min(max(verticalMargin, Self.minVerticalMargin), Self.maxVerticalMargin)
        copy.paragraphSpacing = min(max(paragraphSpacing, 0), 40)
        return copy
    }
}
