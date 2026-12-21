import Foundation
import Observation

/// 应用内语言（对应 Android 原版 `data/LangSettings.kt` 的 `AppLanguage`）。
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
        case .system: return I18n.t("跟随系统")
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .en: return "English"
        case .ja: return "日本語"
        }
    }

    /// 该选项对应的系统 Locale（跟随系统时取 `Locale.current`）。
    public var locale: Locale {
        self == .system ? Locale.current : Locale(identifier: rawValue)
    }

    public init(stored: String?) {
        self = AppLanguage(rawValue: stored ?? "") ?? .system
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
/// 对应原版 `LangSettings`：默认跟随系统，可选简体中文 / 繁體中文 / English / 日本語。
@Observable
public final class LanguageSettings: @unchecked Sendable {
    public static let shared = LanguageSettings()
    public static let storageKey = "app_language"

    @ObservationIgnored private let defaults: UserDefaults
    public private(set) var language: AppLanguage

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.language = AppLanguage(stored: defaults.string(forKey: Self.storageKey))
    }

    public func setLanguage(_ value: AppLanguage) {
        guard language != value else { return }
        language = value
        defaults.set(value.rawValue, forKey: Self.storageKey)
    }

    /// 当前实际生效的 Locale（供 `.environment(\.locale, ...)` 与日期格式化使用）。
    public var resolvedLocale: Locale { language.locale }

    /// 当前实际生效的文字 / 语言类别。
    public var resolvedScript: I18nScript { I18n.script(for: language) }
}

/// 四语查表（对应原版 `data/I18n.kt`）：
/// 以简体中文原文为 key，`I18n.t("推荐")`。
/// - 繁體：优先查显式词条，缺条目按常用简繁字表逐字转换；
/// - English / 日本語：查表，缺条目回落简体中文，不会显示空白。
public enum I18n {
    public static let sourceLanguage: AppLanguage = .zhHans

    /// 解析语言对应的文字 / 语言类别。`.system` 时按给定系统 Locale 判断。
    public static func script(for language: AppLanguage, systemLocale: Locale = .current) -> I18nScript {
        switch language {
        case .zhHans: return .hans
        case .zhHant: return .hant
        case .en: return .en
        case .ja: return .ja
        case .system: return script(for: systemLocale)
        }
    }

    /// 判断系统 Locale 的语言；不支持的语种回落简体中文（与上游一致）。
    public static func script(for locale: Locale) -> I18nScript {
        let id = locale.identifier
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if id == "zh" || id.hasPrefix("zh-") {
            if id.contains("hant") { return .hant }
            if id.contains("hans") { return .hans }
            if id.contains("-tw") || id.contains("-hk") || id.contains("-mo") { return .hant }
            return .hans
        }
        if id == "ja" || id.hasPrefix("ja-") { return .ja }
        if id == "en" || id.hasPrefix("en-") { return .en }
        return .hans
    }

    /// 网页接口使用的语言判断：返回语言码（zh / ja / en…）与是否繁体中文。
    public static func webLanguageInfo(_ locale: Locale) -> (language: String, traditional: Bool) {
        let lang = locale.language.languageCode?.identifier.lowercased() ?? "zh"
        let region = locale.region?.identifier.uppercased() ?? ""
        let script = locale.language.script?.identifier.lowercased() ?? ""
        let traditional = script == "hant" || ["TW", "HK", "MO"].contains(region)
        return (lang, traditional)
    }

    /// 网页接口的 `Accept-Language`，跟随界面语言（标签译文才会是用户看得懂的那一种）。
    public static func webAcceptLanguage(locale: Locale = LanguageSettings.shared.resolvedLocale) -> String {
        let info = webLanguageInfo(locale)
        if info.language == "ja" { return "ja-JP" }
        if info.language == "zh" { return info.traditional ? "zh-TW" : "zh-CN" }
        return "en-US"
    }

    /// 纯函数翻译：不读全局状态，便于测试与后台线程使用。
    public static func translate(
        _ zh: String,
        language: AppLanguage,
        systemLocale: Locale = .current
    ) -> String {
        switch script(for: language, systemLocale: systemLocale) {
        case .hans:
            return zh
        case .hant:
            return maps.hant[zh] ?? toTraditional(zh)
        case .en:
            return maps.en[zh] ?? zh
        case .ja:
            return maps.ja[zh] ?? zh
        }
    }

    /// 当前界面语言翻译（读取 `LanguageSettings.shared.language`，SwiftUI 会建立观测依赖）。
    @inline(__always)
    public static func t(_ zh: String) -> String {
        translate(zh, language: LanguageSettings.shared.language)
    }

    /// 带占位符的翻译：原文与译文里用 `{0}`、`{1}`… 表示参数。
    public static func format(_ template: String, args: [String]) -> String {
        fill(t(template), args: args)
    }

    /// 便捷重载：`I18n.f("共 {0} 页", "12")`。
    public static func f(_ zh: String, _ args: String...) -> String {
        fill(t(zh), args: args)
    }

    /// 测试用：按指定语言翻译并填入参数。
    public static func format(
        _ template: String,
        args: [String],
        language: AppLanguage,
        systemLocale: Locale = .current
    ) -> String {
        fill(translate(template, language: language, systemLocale: systemLocale), args: args)
    }

    private static func fill(_ text: String, args: [String]) -> String {
        guard !args.isEmpty, text.contains("{") else { return text }
        var out = ""
        out.reserveCapacity(text.count)
        var index = text.startIndex
        while index < text.endIndex {
            let ch = text[index]
            if ch == "{",
               let close = text[index...].firstIndex(of: "}"),
               close > text.index(after: index) {
                let digits = text[text.index(after: index)..<close]
                if !digits.isEmpty, digits.allSatisfy(\.isNumber), let position = Int(digits),
                   args.indices.contains(position) {
                    out.append(args[position])
                    index = text.index(after: close)
                    continue
                }
            }
            out.append(ch)
            index = text.index(after: index)
        }
        return out
    }

    /// 简繁常用字表（两字一组：简 繁），与上游 `I18n.kt` 的 `hanMap` 一致。
    private static let hanMap: [Character: Character] = {
        let pairs =
            "这這 个個 来來 说說 时時 间間 问問 题題 为為 对對 们們 吗嗎 样樣 么麼 还還 " +
            "实實 现現 网網 络絡 设設 备備 开開 关關 点點 与與 并並 后後 里裡 发發 图圖 " +
            "书書 读讀 线線 让讓 两兩 边邊 无無 视視 应應 该該 会會 过過 经經 软軟 显顯 " +
            "单單 双雙 于於 荐薦 标標 号號 览覽 观觀 据據 语語 現現 關關 錄錄 页頁 质質 " +
            "缓緩 译譯 检檢 题題 夹夾 类類 画畫 动動 说說 载載 图圖 缩縮 紧緊 凑湊 准準 " +
            "宽寬 闭閉 启啓 源來源來 词詞 单單 响響 认認 链鏈 历歷 录錄 师師 删刪 确確 " +
            "败敗 暂暫 辑輯 这這 篇篇 没沒 试試 关關 标签標籤 简簡 下载載 选選 统統 随隨 " +
            "频頻 隔隔 後後 時時 许許 过濾濾 锁鎖 级級 档檔 顺順 钻鑽 瀏瀏 記記 还還 註註 " +
            "侧側 栏欄 钮鈕 弹彈 层層 图圖 镜鏡 转轉 录錄 画畫 册冊 帐帳 户戶 讯訊 结結 " +
            "论論 获獲 数數 额額 页頁 项項 类類 属屬 遗遺 侦偵 测測 谈談 请請 谢謝 赞讚"
        var map: [Character: Character] = [:]
        for token in pairs.split(separator: " ") where token.count >= 2 {
            map[token.first!] = token[token.index(after: token.startIndex)]
        }
        return map
    }()

    /// 逐字简繁转换；不在表里的字原样保留。
    static func toTraditional(_ text: String) -> String {
        String(text.map { hanMap[$0] ?? $0 })
    }

    private struct Maps: Sendable {
        let hant: [String: String]
        let en: [String: String]
        let ja: [String: String]
    }

    private static let maps: Maps = {
        func load(_ name: String) -> [String: String] {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
                return [:]
            }
            return object
        }
        return Maps(hant: load("I18n_hant"), en: load("I18n_en"), ja: load("I18n_ja"))
    }()

    /// 供测试检查三语词表是否齐全（不对外暴露内容）。
    static var mapKeySets: (hant: Set<String>, en: Set<String>, ja: Set<String>) {
        (.init(maps.hant.keys), .init(maps.en.keys), .init(maps.ja.keys))
    }
}
