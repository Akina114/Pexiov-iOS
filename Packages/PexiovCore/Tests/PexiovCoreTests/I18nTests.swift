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

    @Test func systemLocaleResolutionIsConsistentAcrossAllOutputs() {
        #expect(ResolvedLanguage.resolve(locale: Locale(identifier: "zh-Hans-CN")) == .zhHans)
        #expect(ResolvedLanguage.resolve(locale: Locale(identifier: "zh_CN")) == .zhHans)
        #expect(ResolvedLanguage.resolve(locale: Locale(identifier: "zh-Hant-TW")) == .zhHant)
        #expect(ResolvedLanguage.resolve(locale: Locale(identifier: "zh-Hant")) == .zhHant)
        #expect(ResolvedLanguage.resolve(locale: Locale(identifier: "zh_TW")) == .zhHant)
        #expect(ResolvedLanguage.resolve(locale: Locale(identifier: "zh-HK")) == .zhHant)
        #expect(ResolvedLanguage.resolve(locale: Locale(identifier: "zh-Hans-TW")) == .zhHans)
        #expect(ResolvedLanguage.resolve(locale: Locale(identifier: "en-US")) == .en)
        #expect(ResolvedLanguage.resolve(locale: Locale(identifier: "ja-JP")) == .ja)

        // 不支持的语种统一回落简体中文（UI、Locale、Accept-Language、Pixivision 一致）
        let french = ResolvedLanguage.resolve(locale: Locale(identifier: "fr-FR"))
        #expect(french == .zhHans)
        #expect(french.script == .hans)
        #expect(french.acceptLanguage == "zh-CN")
        #expect(french.pixivisionCode == "zh")
        #expect(I18n.webAcceptLanguage(locale: Locale(identifier: "fr-FR")) == "zh-CN")
        #expect(I18n.script(for: .system, systemLocale: Locale(identifier: "ja_JP")) == .ja)
        #expect(I18n.script(for: .system, systemLocale: Locale(identifier: "zh-Hant-HK")) == .hant)
    }

    // MARK: - Translation lookup via String Catalog & Semantic Keys

    @Test func allFourLanguagesAreCompiledAndLoaded() {
        #expect(I18n.loadedLanguages == Set(ResolvedLanguage.allCases))
    }

    @Test func stringCatalogCoversAllFourLanguagesWithoutUntranslatedEntries() throws {
        let strings = try loadCatalogStrings()
        #expect(strings.count >= 1000)

        let requiredLanguages = ["zh-Hans", "zh-Hant", "en", "ja"]
        for (key, entry) in strings {
            #expect(key.allSatisfy { $0.isASCII }, "Key must be ASCII semantic identifier: \(key)")
            let locs = try #require(entry["localizations"] as? [String: [String: Any]], "Missing localizations for \(key)")
            for lang in requiredLanguages {
                let loc = try #require(locs[lang], "Missing \(lang) for \(key)")
                if let unit = loc["stringUnit"] as? [String: Any] {
                    #expect((unit["state"] as? String) == "translated", "Untranslated \(lang) for \(key)")
                    let value = (unit["value"] as? String) ?? ""
                    #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty \(lang) for \(key)")
                } else if let variations = loc["variations"] as? [String: Any],
                          let plural = variations["plural"] as? [String: [String: Any]] {
                    for form in ["one", "other"] {
                        let formEntry = try #require(plural[form], "Missing plural.\(form) in \(lang) for \(key)")
                        let unit = try #require(formEntry["stringUnit"] as? [String: Any])
                        #expect((unit["state"] as? String) == "translated", "Untranslated plural.\(form) \(lang) for \(key)")
                        let value = (unit["value"] as? String) ?? ""
                        #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty plural.\(form) \(lang) for \(key)")
                    }
                } else {
                    Issue.record("Unexpected localization entry shape for \(key) [\(lang)]")
                }
            }
        }
    }

    @Test func everyCatalogKeyResolvesFromCompiledBundles() throws {
        let strings = try loadCatalogStrings()
        for language in ResolvedLanguage.allCases {
            for key in strings.keys {
                let value = I18n.translate(key, resolved: language)
                #expect(value != key, "\(key) missing from compiled \(language.rawValue) bundle")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty translation for \(key) [\(language.rawValue)]")
            }
        }
    }

    @Test func catalogPlaceholdersMatchAcrossLanguagesAndPluralRulesStaySimple() throws {
        let strings = try loadCatalogStrings()
        for (key, entry) in strings {
            var baseline: [String]?
            for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
                for value in try localizedValues(entry, language: language) {
                    let signature = placeholderSignature(value)
                    if let baseline {
                        #expect(signature == baseline, "Placeholder mismatch for \(key) [\(language)]: \(signature) vs \(baseline)")
                    } else {
                        baseline = signature
                    }
                }
            }
            let signature = baseline ?? []
            let locs = try #require(entry["localizations"] as? [String: [String: Any]])
            let hasPlural = locs.values.contains { ($0["variations"] as? [String: Any])?["plural"] != nil }
            if hasPlural {
                let numericCount = signature.filter { $0 == "lld" }.count
                #expect(numericCount == 1 && signature.first == "lld", "Plural key \(key) must have exactly one numeric placeholder at argument 1: \(signature)")
            }
        }
    }

    @Test func l10nSourceMatchesCatalogKeysAndArities() throws {
        let strings = try loadCatalogStrings()
        let sourceURL = repositoryRootURL()
            .appendingPathComponent("Packages/PexiovCore/Sources/PexiovCore/L10n.swift")
        let source = try String(contentsOf: sourceURL, encoding: .utf8)
        let callRegex = try NSRegularExpression(pattern: #"I18n\.(t|f|formatCount|format)\("([^"]+)""#)
        let nsSource = source as NSString
        var referenced = Set<String>()
        var observedArities: [String: Set<Int>] = [:]
        for match in callRegex.matches(in: source, range: NSRange(location: 0, length: nsSource.length)) {
            let method = nsSource.substring(with: match.range(at: 1))
            let key = nsSource.substring(with: match.range(at: 2))
            referenced.insert(key)
            let arity: Int
            switch method {
            case "t":
                arity = 0
            case "formatCount":
                arity = 1
            case "format":
                // `args: [...]` helper calls
                continue
            case "f":
                let start = match.range.location + match.range.length
                let rest = extractBalancedRest(in: nsSource, from: start)
                let trimmed = rest.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix(",") {
                    arity = countTopLevelArguments(String(trimmed.dropFirst()))
                } else {
                    arity = 0
                }
            default:
                continue
            }
            observedArities[key, default: []].insert(arity)
        }
        let catalogKeys = Set(strings.keys)
        #expect(referenced == catalogKeys, "L10n.swift is out of sync with Localizable.xcstrings; run `python3 scripts/gen_l10n.py`")

        let helperKeys: Set<String> = ["common.bookmarks_compact", "novel.bookmarks_compact"]
        for (key, entry) in strings where !helperKeys.contains(key) {
            let values = try localizedValues(entry, language: "zh-Hans")
            let expectedArity = placeholderSignature(values[0]).count
            let actual = observedArities[key] ?? []
            #expect(actual == [expectedArity], "Arity mismatch in L10n.swift for \(key): expected \(expectedArity), got \(actual)")
        }
    }

    @Test func infoPlistCatalogCoversAllFourLanguages() throws {
        let url = repositoryRootURL().appendingPathComponent("Pexiov/Resources/InfoPlist.xcstrings")
        let data = try Data(contentsOf: url)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: [String: Any]])
        for key in ["NSPhotoLibraryAddUsageDescription", "NSPhotoLibraryUsageDescription"] {
            let entry = try #require(strings[key], "Missing \(key)")
            let locs = try #require(entry["localizations"] as? [String: [String: Any]])
            for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
                let values = try localizedValues(entry, language: language)
                let loc = try #require(locs[language])
                let unit = try #require(loc["stringUnit"] as? [String: Any])
                #expect((unit["state"] as? String) == "translated", "Untranslated \(key) [\(language)]")
                #expect(values.count == 1 && !(values.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    @Test func englishAndJapaneseLookup() {
        #expect(I18n.translate("common.for_you", language: .en) == "For you")
        #expect(I18n.translate("common.ranking", language: .en) == "Ranking")
        #expect(I18n.translate("common.feed", language: .en) == "Feed")
        #expect(I18n.translate("common.saved", language: .en) == "Saved")
        #expect(I18n.translate("common.profile", language: .en) == "Profile")
        #expect(I18n.translate("common.settings", language: .en) == "Settings")
        #expect(I18n.translate("common.for_you", language: .ja) == "おすすめ")
        #expect(I18n.translate("common.settings", language: .ja) == "設定")
        #expect(I18n.translate("common.close", language: .ja) == "閉じる")
        #expect(I18n.translate("common.retry", language: .ja) == "再試行")
    }

    @Test func simplifiedAndTraditionalLookup() {
        #expect(I18n.translate("common.for_you", language: .zhHans) == "推荐")
        #expect(I18n.translate("common.settings", language: .zhHant) == "設定")
        #expect(I18n.translate("common.for_you", language: .zhHant) == "推薦")
        #expect(I18n.translate("common.feed", language: .zhHant) == "動態")
    }

    @Test func missingKeysFallBackSafely() {
        #expect(I18n.translate("missing.nonexistent_key", language: .en) == "missing.nonexistent_key")
        #expect(I18n.translate("missing.nonexistent_key", language: .ja) == "missing.nonexistent_key")
    }

    @Test func languageSelectionTranslations() {
        #expect(I18n.translate("onboarding.language", language: .en) == "Language")
        #expect(I18n.translate("onboarding.language", language: .ja) == "言語")
        #expect(I18n.translate("onboarding.language", language: .zhHant) == "語言")
        #expect(I18n.translate("onboarding.choose_language", language: .en) == "Choose language")
        #expect(I18n.translate("onboarding.choose_language", language: .ja) == "言語を選択")
        #expect(I18n.translate("onboarding.choose_language", language: .zhHant) == "選擇語言")
        #expect(I18n.translate("common.follow_system", language: .en) == "Follow system")
        #expect(I18n.translate("common.follow_system", language: .ja) == "システムに合わせる")
        #expect(I18n.translate("common.follow_system", language: .zhHant) == "跟隨系統")
    }

    @Test func systemLanguageUsesGivenLocale() {
        #expect(I18n.translate("common.for_you", language: .system, systemLocale: Locale(identifier: "en-US")) == "For you")
        #expect(I18n.translate("common.for_you", language: .system, systemLocale: Locale(identifier: "ja-JP")) == "おすすめ")
        #expect(I18n.translate("common.for_you", language: .system, systemLocale: Locale(identifier: "zh-TW")) == "推薦")
        #expect(I18n.translate("common.for_you", language: .system, systemLocale: Locale(identifier: "zh-CN")) == "推荐")
    }

    @Test func formatReplacesPlaceholdersAndHandlesEnglishPlurals() {
        #expect(I18n.format("detail.start_reading_pages", args: ["12"], language: .zhHans) == "开始阅读 · 共 12 页")
        #expect(I18n.format("detail.start_reading_pages", args: ["12"], language: .en) == "Start reading · 12 pages")
        #expect(I18n.format("detail.start_reading_pages", args: ["1"], language: .en) == "Start reading · 1 page")
        #expect(I18n.formatCount("detail.start_reading_pages", count: 1, resolved: .en) == "Start reading · 1 page")
        #expect(I18n.formatCount("detail.start_reading_pages", count: 0, resolved: .en) == "Start reading · 0 pages")
        #expect(I18n.formatCount("comment.comments", count: 1, resolved: .en) == "1 comment")
        #expect(I18n.formatCount("comment.comments", count: 5, resolved: .en) == "5 comments")
        #expect(I18n.formatCount("favorite.local_favorites_failed_to_sync", count: 1, resolved: .en) == "1 local favorite failed to sync; will retry later")
        #expect(I18n.formatCount("favorite.local_favorites_failed_to_sync", count: 3, resolved: .en) == "3 local favorites failed to sync; will retry later")
        #expect(I18n.format("download.pages_failed", args: ["1", "timeout"], resolved: .en) == "1 page failed: timeout")
        #expect(I18n.format("download.pages_failed", args: ["2", "timeout"], resolved: .en) == "2 pages failed: timeout")
        #expect(I18n.format("download.saved_pages_failed", args: ["1", "2"], resolved: .en) == "Saved 1 page, 2 failed")
        #expect(I18n.format("download.saved_pages_failed", args: ["3", "1"], resolved: .en) == "Saved 3 pages, 1 failed")
        #expect(I18n.format("fanbox.found_posts_tagged_across_all", args: ["1", "cat"], resolved: .en) == "Found 1 post tagged #cat across all creators")
        #expect(I18n.format("fanbox.found_posts_tagged_across_all", args: ["4", "cat"], resolved: .en) == "Found 4 posts tagged #cat across all creators")
        #expect(I18n.format("detail.start_reading_pages", args: ["12"], language: .ja) == "読み始める · 全 12 ページ")
        #expect(I18n.format("common.label", args: ["a", "b"], language: .zhHans) == "a · b")
    }

    @Test func formatTemplateSupportsMultipleNumericPlaceholders() {
        let en = Locale(identifier: "en")
        #expect(I18n.formatTemplate("%1$lld + %2$lld = %3$@", args: ["2", "3", "5"], locale: en) == "2 + 3 = 5")
        #expect(I18n.formatTemplate("%lld / %lld", args: ["10", "4"], locale: en) == "10 / 4")
        #expect(I18n.formatTemplate("%1$@: %2$lld", args: ["count", "42"], locale: en) == "count: 42")
        #expect(I18n.formatTemplate("%1$lld + %2$lld = %3$@", args: ["2", "3.5", "5"], locale: en) == "2 + 3.5 = 5")
        #expect(I18n.formatTemplate("%1$llu + %2$lli", args: ["7", "-3"], locale: en) == "7 + -3")
        #expect(I18n.formatTemplate("%1$llu + %2$lli", args: ["1.2K", "3.5"], locale: en) == "1.2K + 3.5")
        #expect(I18n.formatTemplate("100%%lld = %lld", args: ["1.2K"], locale: en) == "100%lld = 1.2K")
        #expect(I18n.formatTemplate("%1$02lld / %2$02lld", args: ["5", "9"], locale: en) == "05 / 09")
        #expect(I18n.formatTemplate("%02lld / %02lld", args: ["5", "9"], locale: en) == "05 / 09")
        #expect(I18n.formatTemplate("%1$02lld / %2$02lld", args: ["a", "b"], locale: en) == "a / b")
        #expect(I18n.numericArgumentIndexes(in: "%1$@: %2$lld") == [1])
        #expect(I18n.numericArgumentIndexes(in: "%lld / %lld") == [0, 1])
        #expect(I18n.numericArgumentIndexes(in: "%1$llu + %2$lli") == [0, 1])
        #expect(I18n.numericArgumentIndexes(in: "100%%lld = %lld") == [0])
        #expect(I18n.numericArgumentIndexes(in: "%1$02lld / %2$02lld") == [0, 1])
    }

    @Test func generatedSymbolsResolveNonEmpty() {
        #expect(!L10n.commonForYou.isEmpty)
        #expect(!L10n.commentComments(1).isEmpty)
        #expect(!L10n.detailStartReadingPages(3).isEmpty)
    }

    @Test func compactBookmarksFormatSafelyWithoutGarbageNumbers() {
        // 精确计数（< 1000）保持单复数
        #expect(L10n.commonBookmarksCompact(1, language: .en) == "1 bookmark")
        #expect(L10n.commonBookmarksCompact(42, language: .en) == "42 bookmarks")
        #expect(L10n.novelBookmarksCompact(1, language: .en) == " · 1 bookmark")
        // 紧凑计数（>= 1000 / >= 10000）走 %@ 模板，绝不出现指针乱码
        #expect(L10n.commonBookmarksCompact(1200, language: .en) == "1.2K bookmarks")
        #expect(L10n.novelBookmarksCompact(1200, language: .en) == " · 1.2K bookmarks")
        #expect(L10n.commonBookmarksCompact(12000, language: .zhHans) == "1.2万 收藏")
        #expect(L10n.commonBookmarksCompact(12000, language: .zhHant) == "1.2萬 收藏")
        #expect(L10n.commonBookmarksCompact(12000, language: .ja) == "1.2万 ブックマーク")
        // 防御性降级：即便误把非整数字符串传给 %lld 模板，也绝不输出内存地址乱码
        #expect(I18n.format("common.bookmarks", args: ["1.2万"], resolved: .zhHans) == "1.2万 收藏")
        #expect(I18n.format("common.bookmarks", args: ["1.2K"], resolved: .en) == "1.2K bookmarks")
    }

    @Test func appFormatBindsResolvedLocale() {
        #expect(AppFormat.compactCount(1200, language: .en) == "1.2K")
        #expect(AppFormat.compactCount(12000, language: .en) == "12K")
        #expect(AppFormat.compactCount(999, language: .en) == "999")
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        #expect(AppFormat.monthDay(date, timeZone: tokyo, language: .en) == "Nov 15")
        #expect(AppFormat.monthDay(date, timeZone: tokyo, language: .zhHans) == "11月15日")
        #expect(AppFormat.monthDay(date, timeZone: tokyo, language: .zhHant) == "11月15日")
        #expect(AppFormat.monthDay(date, timeZone: tokyo, language: .ja) == "11月15日")
        let enDateTime = AppFormat.dateTime(date, language: .en)
        let zhDateTime = AppFormat.dateTime(date, language: .zhHans)
        #expect(enDateTime.contains("2023"))
        #expect(zhDateTime.contains("2023年"))
        #expect(enDateTime != zhDateTime)
    }

    @Test func downloadFailureReasonRoundTripsLanguageIndependently() {
        let reason = DownloadFailureReason.timedOut
        #expect(reason.encoded == "code:timed_out")
        #expect(DownloadFailureReason(encoded: reason.encoded) == .timedOut)
        let http = DownloadFailureReason.http(404)
        #expect(DownloadFailureReason(encoded: http.encoded) == .http(404))
        let legacy = DownloadFailureReason(encoded: "旧版纯文本错误")
        #expect(legacy == .custom("旧版纯文本错误"))
        #expect(legacy.localizedMessage == "旧版纯文本错误")
    }

    // MARK: - Catalog helpers

    private func repositoryRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // PexiovCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // PexiovCore
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // repository root
    }

    private func catalogURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // PexiovCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // PexiovCore
            .appendingPathComponent("Sources/PexiovCore/Resources/Localizable.xcstrings")
    }

    private func loadCatalogStrings() throws -> [String: [String: Any]] {
        let data = try Data(contentsOf: catalogURL())
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try #require(root["strings"] as? [String: [String: Any]])
    }

    private func localizedValues(_ entry: [String: Any], language: String) throws -> [String] {
        let locs = try #require(entry["localizations"] as? [String: [String: Any]])
        let loc = try #require(locs[language], "Missing \(language)")
        var values: [String] = []
        if let unit = loc["stringUnit"] as? [String: Any] {
            values.append(try #require(unit["value"] as? String))
        }
        if let variations = loc["variations"] as? [String: [String: [String: Any]]] {
            for forms in variations.values {
                for formEntry in forms.values {
                    let unit = try #require(formEntry["stringUnit"] as? [String: Any])
                    values.append(try #require(unit["value"] as? String))
                }
            }
        }
        return values
    }

    /// 返回按参数下标排列的占位符类型（`@` 或 `lld`）；下标从 1 开始，与格式串位置对应。
    private func placeholderSignature(_ value: String) -> [String] {
        let characters = Array(value)
        var byIndex: [Int: String] = [:]
        var nextIndex = 1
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
            var j = i + 1
            var digits = ""
            while j < characters.count, characters[j].isASCII, characters[j].isNumber {
                digits.append(characters[j])
                j += 1
            }
            var index = nextIndex
            if j < characters.count, characters[j] == "$" {
                if let explicit = Int(digits), explicit > 0 { index = explicit }
                j += 1
            }
            let modifiersStart = j
            while j < characters.count, "lhqjzt".contains(characters[j]) {
                j += 1
            }
            let modifiers = String(characters[modifiersStart..<j])
            guard j < characters.count else { break }
            let conversion = characters[j]
            j += 1
            if conversion == "@" {
                byIndex[index] = "@"
            } else if conversion == "d" || conversion == "i" || conversion == "u" {
                byIndex[index] = modifiers == "ll" ? "lld" : "\(modifiers)\(conversion)"
            } else {
                byIndex[index] = "\(modifiers)\(conversion)"
            }
            if index >= nextIndex { nextIndex = index + 1 }
            i = j
        }
        guard let maxIndex = byIndex.keys.max() else { return [] }
        return (1...maxIndex).map { byIndex[$0] ?? "" }
    }

    private func extractBalancedRest(in source: NSString, from start: Int) -> String {
        var depth = 1
        var index = start
        let length = source.length
        while index < length, depth > 0 {
            let ch = source.character(at: index)
            if ch == 40 { // '('
                depth += 1
            } else if ch == 41 { // ')'
                depth -= 1
                if depth == 0 { break }
            }
            index += 1
        }
        return source.substring(with: NSRange(location: start, length: max(0, index - start)))
    }

    private func countTopLevelArguments(_ argumentList: String) -> Int {
        let trimmed = argumentList.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        var depth = 0
        var count = 1
        for ch in trimmed {
            if ch == "(" || ch == "[" {
                depth += 1
            } else if ch == ")" || ch == "]" {
                depth -= 1
            } else if ch == "," && depth == 0 {
                count += 1
            }
        }
        return count
    }

    // MARK: - Persistence & observation

    @MainActor
    @Test func languageSettingsPersistAcrossInstances() {
        let suite = "I18nTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = LanguageSettings(defaults: defaults)
        #expect(first.language == .system)
        #expect(first.resolvedLocale.identifier.isEmpty == false)

        first.setLanguage(.ja)
        #expect(first.language == .ja)
        #expect(first.currentLanguage == .ja)
        #expect(first.currentResolved == .ja)
        #expect(defaults.string(forKey: LanguageSettings.storageKey) == "ja")

        let second = LanguageSettings(defaults: defaults)
        #expect(second.language == .ja)
        #expect(second.resolvedScript == .ja)
        #expect(second.resolvedLocale.identifier.hasPrefix("ja"))

        second.setLanguage(.en)
        #expect(second.resolvedScript == .en)
        #expect(defaults.string(forKey: LanguageSettings.storageKey) == "en")
    }

    @MainActor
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
