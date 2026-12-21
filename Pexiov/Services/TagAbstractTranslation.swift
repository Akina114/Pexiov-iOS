import CryptoKit
import Foundation
import PexiovCore

/// 标签词条简介的译文缓存（对应原版 `TagAbstractTranslation.kt`）。
/// 原文是日文，配了 AI 翻译时翻成界面语言并按「语言 + 原文」摘要存下来；
/// 原文变了摘要跟着变，旧译文自然失效。翻译失败不缓存，下次再试。
@MainActor
enum TagAbstractTranslation {
    private static let maxEntries = 300
    private static var memory: [String: String] = [:]

    static func cached(text: String, language: String) -> String? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let key = cacheKey(text: text, language: language)
        if let hit = memory[key] { return hit }
        guard let stored = storedEntries()[key], !stored.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        memory[key] = stored
        return stored
    }

    static func translate(text: String, language: String) async -> String? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        if let hit = cached(text: text, language: language) { return hit }
        let settings = AiSettings.shared
        guard settings.isReady else { return nil }
        let engine = settings.snapshot()
        guard let raw = try? await AiTranslator.translateText(text: text, engine: engine, language: language) else {
            return nil
        }
        let result = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty, result != text else { return nil }
        let key = cacheKey(text: text, language: language)
        memory[key] = result
        var store = storedEntries()
        store[key] = result
        if store.count >= maxEntries {
            for oldKey in store.keys.filter({ $0 != key }).prefix(maxEntries / 3) {
                store.removeValue(forKey: oldKey)
            }
        }
        UserDefaults.standard.set(store, forKey: PrefsKeys.tagTranslations)
        return result
    }

    private static func storedEntries() -> [String: String] {
        (UserDefaults.standard.dictionary(forKey: PrefsKeys.tagTranslations) as? [String: String]) ?? [:]
    }

    private static func cacheKey(text: String, language: String) -> String {
        let digest = SHA256.hash(data: Data("\(language)\n\(text)".utf8))
        return "t_" + digest.prefix(20).map { String(format: "%02x", $0) }.joined()
    }
}
