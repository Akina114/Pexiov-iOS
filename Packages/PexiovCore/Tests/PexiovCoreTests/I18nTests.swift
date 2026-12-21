import Foundation
import Observation
import Testing
@testable import PexiovCore

@Suite struct I18nTests {

    // MARK: - Language / script resolution

    @Test func appLanguageTagsAndLabels() {
        #expect(AppLanguage.system.tag == "")
        #expect(AppLanguage.zhHans.tag == "zh-CN")
        #expect(AppLanguage.zhHant.tag == "zh-TW")
        #expect(AppLanguage.en.tag == "en")
        #expect(AppLanguage.ja.tag == "ja")
        #expect(AppLanguage.zhHans.nativeLabel == "简体中文")
        #expect(AppLanguage.zhHant.nativeLabel == "繁體中文")
        #expect(AppLanguage.en.nativeLabel == "English")
        #expect(AppLanguage.ja.nativeLabel == "日本語")
        #expect(AppLanguage(stored: "ja") == .ja)
        #expect(AppLanguage(stored: "zh-TW") == .zhHant)
        #expect(AppLanguage(stored: "fr") == .system)
        #expect(AppLanguage(stored: nil) == .system)
        #expect(AppLanguage.allCases.map(\.tag) == ["", "zh-CN", "zh-TW", "en", "ja"])
    }

    @Test func explicitLanguageScripts() {
        #expect(I18n.script(for: .zhHans) == .hans)
        #expect(I18n.script(for: .zhHant) == .hant)
        #expect(I18n.script(for: .en) == .en)
        #expect(I18n.script(for: .ja) == .ja)
    }

    @Test func systemLocaleResolution() {
        #expect(I18n.script(for: Locale(identifier: "zh-Hans-CN")) == .hans)
        #expect(I18n.script(for: Locale(identifier: "zh_CN")) == .hans)
        #expect(I18n.script(for: Locale(identifier: "zh-Hant-TW")) == .hant)
        #expect(I18n.script(for: Locale(identifier: "zh_TW")) == .hant)
        #expect(I18n.script(for: Locale(identifier: "zh-HK")) == .hant)
        #expect(I18n.script(for: Locale(identifier: "zh-Hans-TW")) == .hans)
        #expect(I18n.script(for: Locale(identifier: "en-US")) == .en)
        #expect(I18n.script(for: Locale(identifier: "ja-JP")) == .ja)
        // 不支持的语种回落简体中文（与上游一致）
        #expect(I18n.script(for: Locale(identifier: "fr-FR")) == .hans)
        #expect(I18n.script(for: .system, systemLocale: Locale(identifier: "ja_JP")) == .ja)
        #expect(I18n.script(for: .system, systemLocale: Locale(identifier: "zh-Hant-HK")) == .hant)
    }

    // MARK: - Translation lookup

    @Test func englishAndJapaneseLookup() {
        #expect(I18n.translate("推荐", language: .en) == "For you")
        #expect(I18n.translate("排行", language: .en) == "Ranking")
        #expect(I18n.translate("动态", language: .en) == "Feed")
        #expect(I18n.translate("星标", language: .en) == "Saved")
        #expect(I18n.translate("我的", language: .en) == "Profile")
        #expect(I18n.translate("设置", language: .en) == "Settings")
        #expect(I18n.translate("推荐", language: .ja) == "おすすめ")
        #expect(I18n.translate("设置", language: .ja) == "設定")
        #expect(I18n.translate("关闭", language: .ja) == "閉じる")
        #expect(I18n.translate("重试", language: .ja) == "再試行")
    }

    @Test func simplifiedPassThroughAndTraditionalLookup() {
        #expect(I18n.translate("推荐", language: .zhHans) == "推荐")
        #expect(I18n.translate("设置", language: .zhHant) == "設定")
        #expect(I18n.translate("推荐", language: .zhHant) == "推薦")
        #expect(I18n.translate("动态", language: .zhHant) == "動態")
    }

    @Test func missingKeysFallBackSafely() {
        #expect(I18n.translate("这个键没有译文喵", language: .en) == "这个键没有译文喵")
        #expect(I18n.translate("这个键没有译文喵", language: .ja) == "这个键没有译文喵")
        // 繁體缺词条时逐字转换
        #expect(I18n.translate("这", language: .zhHant) == "這")
        #expect(I18n.translate("关", language: .zhHant) == "關")
    }

    @Test func languageSelectionTranslations() {
        #expect(I18n.translate("语言", language: .en) == "Language")
        #expect(I18n.translate("语言", language: .ja) == "言語")
        #expect(I18n.translate("语言", language: .zhHant) == "語言")
        #expect(I18n.translate("选择语言", language: .en) == "Choose language")
        #expect(I18n.translate("选择语言", language: .ja) == "言語を選択")
        #expect(I18n.translate("选择语言", language: .zhHant) == "選擇語言")
        #expect(I18n.translate("跟随系统", language: .en) == "Follow system")
        #expect(I18n.translate("跟随系统", language: .ja) == "システムに合わせる")
        #expect(I18n.translate("跟随系统", language: .zhHant) == "跟隨系統")
    }

    @Test func systemLanguageUsesGivenLocale() {
        #expect(I18n.translate("推荐", language: .system, systemLocale: Locale(identifier: "en-US")) == "For you")
        #expect(I18n.translate("推荐", language: .system, systemLocale: Locale(identifier: "ja-JP")) == "おすすめ")
        #expect(I18n.translate("推荐", language: .system, systemLocale: Locale(identifier: "zh-TW")) == "推薦")
        #expect(I18n.translate("推荐", language: .system, systemLocale: Locale(identifier: "zh-CN")) == "推荐")
    }

    @Test func formatReplacesPlaceholders() {
        #expect(I18n.format("共 {0} 页", args: ["12"], language: .zhHans) == "共 12 页")
        #expect(I18n.format("共 {0} 页", args: ["12"], language: .en) == "12 pages")
        #expect(I18n.format("共 {0} 页", args: ["12"], language: .ja) == "全 12 ページ")
        // 占位符按参数顺序下标替换，不受参数中花括号影响
        #expect(I18n.format("{0} · {1}", args: ["{1}", "b"], language: .zhHans) == "{1} · b")
        // 缺失参数时原样保留占位符
        #expect(I18n.format("共 {0} 页 {1}", args: ["3"], language: .zhHans) == "共 3 页 {1}")
    }

    // MARK: - Maps

    @Test func translationTablesCoverSameKeys() {
        let sets = I18n.mapKeySets
        #expect(!sets.en.isEmpty)
        #expect(sets.en == sets.ja)
        #expect(sets.en == sets.hant)
        for key in ["推荐", "设置", "语言", "跟随系统", "选择语言", "共 {0} 页"] {
            #expect(sets.en.contains(key), "missing English key: \(key)")
            #expect(sets.ja.contains(key), "missing Japanese key: \(key)")
            #expect(sets.hant.contains(key), "missing Traditional key: \(key)")
        }
    }

    @Test func everyTranslationIsNonEmpty() {
        for key in I18n.mapKeySets.en {
            for language in [AppLanguage.zhHans, .zhHant, .en, .ja] {
                if language == .zhHans { continue }
                let value = I18n.translate(key, language: language)
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    // MARK: - Persistence & observation

    @Test func languageSettingsPersistAcrossInstances() {
        let suite = "I18nTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = LanguageSettings(defaults: defaults)
        #expect(first.language == .system)
        #expect(first.resolvedLocale.identifier.isEmpty == false)

        first.setLanguage(.ja)
        #expect(first.language == .ja)
        #expect(defaults.string(forKey: LanguageSettings.storageKey) == "ja")

        let second = LanguageSettings(defaults: defaults)
        #expect(second.language == .ja)
        #expect(second.resolvedScript == .ja)
        #expect(second.resolvedLocale.identifier.hasPrefix("ja"))

        second.setLanguage(.en)
        #expect(second.resolvedScript == .en)
        #expect(defaults.string(forKey: LanguageSettings.storageKey) == "en")
    }

    @Test func languageChangeIsObservable() {
        let suite = "I18nTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = LanguageSettings(defaults: defaults)

        final class Counter: @unchecked Sendable {
            var value = 0
        }
        let changes = Counter()
        withObservationTracking {
            _ = settings.language
        } onChange: {
            changes.value += 1
        }
        settings.setLanguage(.zhHant)
        #expect(changes.value == 1)
        #expect(settings.language == .zhHant)
    }
}
