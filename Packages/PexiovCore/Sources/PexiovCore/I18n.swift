import Foundation
import Observation
import os

/// 应用内语言偏好（对应 Android 原版 `data/LangSettings.kt` 的 `AppLanguage`）。
/// rawValue 与落盘偏好一致；`.system` 留空 `tag` 表示跟随系统。
public enum AppLanguage: String, CaseIterable, Hashable, Sendable {
    case system = "system"
    case zhHans = "zh-CN"
    case zhHant = "zh-TW"
    case en = "en"
    case ja = "ja"

    /// 写入 `Locale` / 请求头的语言标签；跟随系统时为空串。
    public var tag: String {
        self == .system ? "" : rawValue
    }

    /// 语言名称：有自己文字的语言用本名展示，跟随系统用当前界面语言展示。
    public var nativeLabel: String {
        switch self {
        case .system: return L10n.commonFollowSystem
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .en: return "English"
        case .ja: return "日本語"
        }
    }

    /// 该选项对应的归一化 Locale（与界面、接口、日期格式统一口径）。
    public var locale: Locale {
        ResolvedLanguage.resolve(self).locale
    }

    public init(stored: String?) {
        self = AppLanguage(rawValue: stored ?? "") ?? .system
    }
}

/// 归一化后的实际生效语言（全 App 单一事实来源）。
/// 无论用户选择具体语言还是 `.system`，所有 UI 文案、Locale、HTTP `Accept-Language`、
/// Pixivision 站点码、Tag 译名优先级、AI 默认目标语言都从同一个 `ResolvedLanguage` 派生。
public enum ResolvedLanguage: String, CaseIterable, Hashable, Sendable {
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case en = "en"
    case ja = "ja"

    public var locale: Locale { Locale(identifier: rawValue) }

    public var script: I18nScript {
        switch self {
        case .zhHans: return .hans
        case .zhHant: return .hant
        case .en: return .en
        case .ja: return .ja
        }
    }

    /// 网页与 API 请求头 `Accept-Language`（归一化 BCP 47 标签）。
    public var acceptLanguage: String {
        switch self {
        case .zhHans: return "zh-CN"
        case .zhHant: return "zh-TW"
        case .en: return "en-US"
        case .ja: return "ja-JP"
        }
    }

    /// pixivision 站点路径语言码（`zh` / `zh-tw` / `en` / `ja`）。
    public var pixivisionCode: String {
        switch self {
        case .zhHans: return "zh"
        case .zhHant: return "zh-tw"
        case .en: return "en"
        case .ja: return "ja"
        }
    }

    /// AI 翻译默认目标语言。
    public var defaultAITargetLang: String {
        switch self {
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .en: return "English"
        case .ja: return "日本語"
        }
    }

    /// 标签 `tagTranslation` 字段挑选顺序。
    public var tagTranslationOrder: [String] {
        switch self {
        case .ja: return ["ja", "zh_tw", "zh", "en"]
        case .zhHant: return ["zh_tw", "zh", "en"]
        case .zhHans: return ["zh", "zh_tw", "en"]
        case .en: return ["en", "zh", "zh_tw"]
        }
    }

    /// pixpedia 详述语种挑选顺序。
    public var pixpediaDescriptionOrder: [String] {
        switch self {
        case .ja: return ["ja"]
        case .zhHant: return ["zh_tw", "zh", "ja", "en"]
        case .zhHans: return ["zh", "zh_tw", "ja", "en"]
        case .en: return ["en", "ja"]
        }
    }

    /// 将用户偏好解析为受支持的实际生效语言。
    public static func resolve(_ language: AppLanguage, systemLocale: Locale = .current) -> ResolvedLanguage {
        switch language {
        case .zhHans: return .zhHans
        case .zhHant: return .zhHant
        case .en: return .en
        case .ja: return .ja
        case .system: return resolve(locale: systemLocale)
        }
    }

    /// 将任意系统 `Locale` 解析为受支持语言；不支持的语种统一回落 `.zhHans`（与上游一致）。
    public static func resolve(locale: Locale) -> ResolvedLanguage {
        let id = locale.identifier
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        let langCode = locale.language.languageCode?.identifier.lowercased()
        let scriptCode = locale.language.script?.identifier.lowercased()
        let regionCode = locale.region?.identifier.uppercased()

        if langCode == "zh" || id == "zh" || id.hasPrefix("zh-") {
            if scriptCode == "hant" || id.contains("hant") { return .zhHant }
            if scriptCode == "hans" || id.contains("hans") { return .zhHans }
            if let regionCode, ["TW", "HK", "MO"].contains(regionCode) { return .zhHant }
            if id.contains("-tw") || id.contains("-hk") || id.contains("-mo") { return .zhHant }
            return .zhHans
        }
        if langCode == "ja" || id == "ja" || id.hasPrefix("ja-") { return .ja }
        if langCode == "en" || id == "en" || id.hasPrefix("en-") { return .en }
        return .zhHans
    }
}

/// 界面文案使用的文字 / 语言类别。
public enum I18nScript: Sendable, Equatable {
    case hans
    case hant
    case ja
    case en
}

/// 当前语言偏好：持久化到 `UserDefaults`，变更会通知观测它的 SwiftUI 视图刷新。
/// 内部使用 `OSAllocatedUnfairLock` 保护跨线程读取；主线程更新时同步触发 SwiftUI 观测与变更通知。
@Observable
public final class LanguageSettings: @unchecked Sendable {
    public static let shared = LanguageSettings()
    public static let storageKey = "app_language"
    public static let didChangeNotification = Notification.Name("Pexiov.LanguageSettings.didChange")

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let lock: OSAllocatedUnfairLock<AppLanguage>
    public private(set) var language: AppLanguage

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let initial = AppLanguage(stored: defaults.string(forKey: Self.storageKey))
        self.lock = OSAllocatedUnfairLock(initialState: initial)
        self.language = initial
    }

    @MainActor
    public func setLanguage(_ value: AppLanguage) {
        let changed = lock.withLock { current -> Bool in
            guard current != value else { return false }
            current = value
            return true
        }
        guard changed else { return }
        language = value
        defaults.set(value.rawValue, forKey: Self.storageKey)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    /// 线程安全的当前语言偏好快照（供后台线程 / 网络服务使用，不建立 SwiftUI 观测）。
    public var currentLanguage: AppLanguage {
        lock.withLock { $0 }
    }

    /// 当前实际生效语言（读取 `language`，SwiftUI 会建立观测依赖）。
    public var resolved: ResolvedLanguage {
        ResolvedLanguage.resolve(language)
    }

    /// 线程安全的实际生效语言快照（供后台线程 / 网络服务使用）。
    public var currentResolved: ResolvedLanguage {
        ResolvedLanguage.resolve(currentLanguage)
    }

    /// 自动按线程分流的安全读取：主线程读取 `resolved` 建立 SwiftUI 观测，后台线程走锁保护快照。
    public var safeResolved: ResolvedLanguage {
        Thread.isMainThread ? resolved : currentResolved
    }

    /// 当前实际生效的 Locale（供 `.environment(\.locale, ...)` 与日期格式化使用）。
    public var resolvedLocale: Locale { resolved.locale }

    /// 当前实际生效的文字 / 语言类别。
    public var resolvedScript: I18nScript { resolved.script }
}

/// 基于 Apple String Catalog (`Localizable.xcstrings`) 与 `LocalizedStringResource` 的四语本地化引擎。
/// 支持应用内即时热切换、CLDR 复数规则与跨线程安全访问。
public enum I18n {
    public static let sourceLanguage: AppLanguage = .zhHans

    /// 解析语言对应的文字 / 语言类别。`.system` 时按给定系统 Locale 判断。
    public static func script(for language: AppLanguage, systemLocale: Locale = .current) -> I18nScript {
        ResolvedLanguage.resolve(language, systemLocale: systemLocale).script
    }

    /// 判断系统 Locale 的语言；不支持的语种回落简体中文（与上游一致）。
    public static func script(for locale: Locale) -> I18nScript {
        ResolvedLanguage.resolve(locale: locale).script
    }

    /// 网页接口的 `Accept-Language`，跟随界面语言。
    public static func webAcceptLanguage() -> String {
        LanguageSettings.shared.currentResolved.acceptLanguage
    }

    /// 网页接口的 `Accept-Language`（指定 Locale 版本，便于测试）。
    public static func webAcceptLanguage(locale: Locale) -> String {
        ResolvedLanguage.resolve(locale: locale).acceptLanguage
    }

    /// 纯函数翻译：不读全局状态，便于测试与后台线程使用。
    public static func translate(
        _ key: String,
        language: AppLanguage,
        systemLocale: Locale = .current
    ) -> String {
        translate(key, resolved: ResolvedLanguage.resolve(language, systemLocale: systemLocale))
    }

    /// 按归一化语言从 String Catalog 编译产物查表。
    public static func translate(_ key: String, resolved: ResolvedLanguage) -> String {
        localizedTemplate(forKey: key, resolved: resolved)
    }

    /// 当前界面语言翻译（主线程读取 `LanguageSettings.shared.language` 建立 SwiftUI 观测，
    /// 后台线程走锁保护的 `currentLanguage` 避免数据竞争）。
    @inline(__always)
    public static func t(_ key: String) -> String {
        translate(key, resolved: activeResolvedLanguage())
    }

    /// 带占位符的翻译（自动支持 String Catalog 的 `%@` / `%1$@` 与 CLDR 复数 `%lld`）。
    public static func format(_ key: String, args: [String]) -> String {
        format(key, args: args, resolved: activeResolvedLanguage())
    }

    /// 便捷重载：`I18n.f("共 {0} 页", "12")`。
    public static func f(_ key: String, _ args: String...) -> String {
        format(key, args: args, resolved: activeResolvedLanguage())
    }

    /// 便捷重载（整数计数，直接触发 CLDR 复数）：`I18n.f("共 {0} 页", 12)`。
    public static func f(_ key: String, _ count: Int) -> String {
        formatCount(key, count: Int64(count), resolved: activeResolvedLanguage())
    }

    /// 便捷重载（Int64）：`I18n.f("PID：{0}", id)`。
    public static func f(_ key: String, _ count: Int64) -> String {
        formatCount(key, count: count, resolved: activeResolvedLanguage())
    }

    /// 测试用：按指定语言翻译并填入参数。
    public static func format(
        _ key: String,
        args: [String],
        language: AppLanguage,
        systemLocale: Locale = .current
    ) -> String {
        format(key, args: args, resolved: ResolvedLanguage.resolve(language, systemLocale: systemLocale))
    }

    /// 按归一化语言与整数计数格式化（支持测试直接验证英文单复数）。
    public static func formatCount(
        _ key: String,
        count: Int64,
        resolved: ResolvedLanguage
    ) -> String {
        let template = localizedTemplate(forKey: key, resolved: resolved)
        if template.contains("%lld") || template.contains("$lld") || isPluralTemplate(template) {
            return String(format: template, locale: resolved.locale, count)
        }
        return String(format: template, locale: resolved.locale, String(count))
    }

    public static func format(
        _ key: String,
        args: [String],
        resolved: ResolvedLanguage
    ) -> String {
        let template = localizedTemplate(forKey: key, resolved: resolved)
        return formatTemplate(template, args: args, locale: resolved.locale)
    }

    /// 按已取得的模板格式化；支持任意位置的 `%lld` / `%n$lld`（含 `%lli` / `%llu`）、`%@` / `%n$@` 与 stringsdict 复数模板。
    static func formatTemplate(_ template: String, args: [String], locale: Locale) -> String {
        guard !args.isEmpty else { return template }
        let numericIndexes = numericArgumentIndexes(in: template)
        if !numericIndexes.isEmpty {
            if numericIndexes.allSatisfy({ $0 >= 0 && $0 < args.count }) {
                var converted: [CVarArg] = []
                converted.reserveCapacity(args.count)
                var allNumeric = true
                for (index, value) in args.enumerated() {
                    if numericIndexes.contains(index) {
                        guard let number = Int64(value) else {
                            allNumeric = false
                            break
                        }
                        converted.append(number)
                    } else {
                        converted.append(value as NSString)
                    }
                }
                if allNumeric {
                    return String(format: template, locale: locale, arguments: converted)
                }
            }
            // 防御性降级：绝不将 NSString 对象指针传给 %lld/%lli/%llu（否则会打印出内存地址乱码）。
            if isPluralTemplate(template) {
                // `.stringsdict` 无法直接传非整数，先按大整数（other 复数形式）展开再替换占位数字，保留其余参数。
                let sentinel: Int64 = 9_123_456_789_012
                let fallbackArgs: [CVarArg] = args.enumerated().map { index, value -> CVarArg in
                    index == 0 ? sentinel : (value as NSString)
                }
                let expanded = String(format: template, locale: Locale(identifier: "en_US_POSIX"), arguments: fallbackArgs)
                return expanded.replacingOccurrences(of: String(sentinel), with: args[0])
            }
            let safeTemplate = replacingNumericPlaceholdersWithStrings(in: template)
            let fallbackArgs: [CVarArg] = args.map { $0 as NSString }
            return String(format: safeTemplate, locale: locale, arguments: fallbackArgs)
        }
        let cArgs: [CVarArg] = args.map { $0 as NSString }
        return String(format: template, locale: locale, arguments: cArgs)
    }

    private struct NumericPlaceholderMatch {
        let range: Range<Int>
        let argumentIndex: Int
        let isExplicitPositional: Bool
    }

    /// 扫描格式模板中的 `%lld` / `%lli` / `%llu`（含显式位置与宽度/标志修饰），自动跳过 `%%` 转义字面量。
    private static func scanNumericPlaceholders(in template: String) -> [NumericPlaceholderMatch] {
        let characters = Array(template)
        var matches: [NumericPlaceholderMatch] = []
        var nextIndex = 0
        var i = 0
        while i < characters.count {
            guard characters[i] == "%" else {
                i += 1
                continue
            }
            if i + 1 < characters.count, characters[i + 1] == "%" {
                i += 2
                continue
            }
            let start = i
            var j = i + 1
            var digits = ""
            while j < characters.count, characters[j].isASCII, characters[j].isNumber {
                digits.append(characters[j])
                j += 1
            }
            let argumentIndex: Int
            let isExplicitPositional: Bool
            if j < characters.count, characters[j] == "$", let explicit = Int(digits), explicit > 0 {
                argumentIndex = explicit - 1
                isExplicitPositional = true
                j += 1
            } else {
                argumentIndex = nextIndex
                isExplicitPositional = false
                j = i + 1
            }
            // 跳过 flags / width / precision（如 - + 0 空格 # 12 .2）
            while j < characters.count, "-+ #0".contains(characters[j]) {
                j += 1
            }
            while j < characters.count, characters[j].isASCII, characters[j].isNumber {
                j += 1
            }
            if j < characters.count, characters[j] == "." {
                j += 1
                while j < characters.count, characters[j].isASCII, characters[j].isNumber {
                    j += 1
                }
            }
            let modifiersStart = j
            while j < characters.count, "lhqjzt".contains(characters[j]) {
                j += 1
            }
            let modifiers = String(characters[modifiersStart..<j])
            guard j < characters.count else { break }
            let conversion = characters[j]
            j += 1
            if (conversion == "d" || conversion == "i" || conversion == "u"), modifiers == "ll" {
                matches.append(NumericPlaceholderMatch(
                    range: start..<j,
                    argumentIndex: argumentIndex,
                    isExplicitPositional: isExplicitPositional
                ))
            }
            nextIndex = max(nextIndex, argumentIndex + 1)
            i = j
        }
        return matches
    }

    /// 将模板里的 `%lld`/`%lli`/`%llu`（含显式位置）安全改写为 `%@`/`%n$@`，保留 `%%` 字面量不变。
    static func replacingNumericPlaceholdersWithStrings(in template: String) -> String {
        let matches = scanNumericPlaceholders(in: template)
        guard !matches.isEmpty else { return template }
        let characters = Array(template)
        var out = ""
        out.reserveCapacity(characters.count)
        var cursor = 0
        for match in matches {
            if cursor < match.range.lowerBound {
                out.append(contentsOf: characters[cursor..<match.range.lowerBound])
            }
            if match.isExplicitPositional {
                out.append("%\(match.argumentIndex + 1)$@")
            } else {
                out.append("%@")
            }
            cursor = match.range.upperBound
        }
        if cursor < characters.count {
            out.append(contentsOf: characters[cursor..<characters.count])
        }
        return out
    }

    /// 从格式模板中提取需要按 `Int64` 传入的参数下标（0-based）。
    /// stringsdict 复数模板只暴露 `%#@...@`，其计数固定为第 1 个参数。
    static func numericArgumentIndexes(in template: String) -> Set<Int> {
        if isPluralTemplate(template) { return [0] }
        return Set(scanNumericPlaceholders(in: template).map(\.argumentIndex))
    }

    // MARK: - Bundle lookup

    @inline(__always)
    private static func activeResolvedLanguage() -> ResolvedLanguage {
        LanguageSettings.shared.safeResolved
    }

    private static let lprojBundles: [ResolvedLanguage: Bundle] = {
        var result: [ResolvedLanguage: Bundle] = [:]
        for lang in ResolvedLanguage.allCases {
            if let path = Bundle.module.path(forResource: lang.rawValue, ofType: "lproj"),
               let bundle = Bundle(path: path) {
                result[lang] = bundle
            } else {
                assertionFailure("Missing compiled localization bundle for \(lang.rawValue)")
            }
        }
        return result
    }()

    private static func localizedTemplate(forKey key: String, resolved: ResolvedLanguage) -> String {
        guard let bundle = lprojBundles[resolved] else { return key }
        return bundle.localizedString(forKey: key, value: nil, table: "Localizable")
    }

    /// Foundation 对 `.stringsdict` 复数条目返回内部 `__NSLocalizedString` 包装类，
    /// 其 `description` 呈现为 `%#@...` 或内部复数占位。
    private static func isPluralTemplate(_ template: String) -> Bool {
        template.contains("%#@")
    }

    /// 供测试验证所有受支持语种的编译后 Bundle 均可加载。
    static var loadedLanguages: Set<ResolvedLanguage> {
        Set(lprojBundles.keys)
    }
}
