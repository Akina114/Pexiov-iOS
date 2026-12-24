import Combine
import Foundation
import PexiovCore

/// AI 翻译配置（对应 Android 原版 `data/AiSettings.kt`）：
/// 三个引擎槽位各自保存地址 / 模型 / Key；语言与翻译规则共用；Key 只存 Keychain。
@MainActor
final class AiSettings: ObservableObject {
    static let shared = AiSettings()

    private let defaults = UserDefaults.standard

    @Published private(set) var profile = EngineProfile(slot: .primary)
    @Published private(set) var enabled: Bool = false
    @Published private(set) var targetLang: String = AIConstants.defaultTargetLang
    @Published private(set) var noThinking: Bool = true
    @Published private(set) var rulesEnabled: Bool = false
    @Published private(set) var rules: String = ""
    /// 最近一次保存 API Key 到 Keychain 失败时的用户可见提示。
    @Published private(set) var keychainError: String?

    private init() {
        enabled = defaults.bool(forKey: PrefsKeys.aiEnabled)
        profile = loadProfile(EngineSlot.fromId(defaults.string(forKey: PrefsKeys.aiEngine)))
        let storedTarget = defaults.string(forKey: PrefsKeys.aiTarget) ?? ""
        let trimmedTarget = storedTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        targetLang = trimmedTarget.isEmpty ? AIConstants.defaultTargetLang : storedTarget
        if defaults.object(forKey: PrefsKeys.aiNoThinking) != nil {
            noThinking = defaults.bool(forKey: PrefsKeys.aiNoThinking)
        } else {
            noThinking = true
        }
        rules = TranslationRules.normalize(defaults.string(forKey: PrefsKeys.translationRules) ?? "")
        rulesEnabled = defaults.bool(forKey: PrefsKeys.translationRulesEnabled) && !rules.isEmpty
    }

    var engineLabel: String { profile.slot.label }
    var model: String { profile.model }
    var endpoint: String { profile.endpoint }
    var apiKey: String { profile.apiKey }
    var activeRules: String { rulesEnabled ? rules : "" }

    func snapshot() -> TranslationEngine {
        profile.engine(noThinking: noThinking)
    }

    var isReady: Bool {
        enabled && snapshot().ready
    }

    private func keys(for slot: EngineSlot) -> (endpoint: String, model: String, keychain: String) {
        switch slot {
        case .primary:
            return (PrefsKeys.aiEndpoint, PrefsKeys.aiModel, PrefsKeys.kcAiApiKey)
        case .secondary:
            return (PrefsKeys.aiSecondEndpoint, PrefsKeys.aiSecondModel, PrefsKeys.kcAiSecondKey)
        case .ollama:
            return (PrefsKeys.aiOllamaEndpoint, PrefsKeys.aiOllamaModel, PrefsKeys.kcAiOllamaKey)
        }
    }

    func loadProfile(_ slot: EngineSlot) -> EngineProfile {
        let names = keys(for: slot)
        let rawEndpoint = (defaults.string(forKey: names.endpoint) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let endpoint = rawEndpoint.isEmpty ? slot.defaultEndpoint : rawEndpoint
        let rawModel = (defaults.string(forKey: names.model) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let model = rawModel.isEmpty ? slot.defaultModel : rawModel
        let key = KeychainStore.string(forKey: names.keychain) ?? ""
        return EngineProfile(slot: slot, endpoint: endpoint, apiKey: key, model: model)
    }

    func update(enabled: Bool? = nil, draft: EngineProfile? = nil, targetLang: String? = nil, noThinking: Bool? = nil) {
        keychainError = nil
        let slot = draft?.slot ?? profile.slot
        let names = keys(for: slot)
        let source = draft ?? profile
        let endpoint = source.endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = source.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = source.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextProfile = EngineProfile(slot: slot, endpoint: endpoint, apiKey: apiKey, model: model)

        if apiKey.isEmpty {
            KeychainStore.delete(names.keychain)
        } else {
            do {
                try KeychainStore.setThrowing(apiKey, forKey: names.keychain)
            } catch {
                AppLog.storage.error("ai api key keychain write failed: \(String(describing: error), privacy: .public)")
                keychainError = I18n.t("保存 API Key 失败，请检查钥匙串")
                return
            }
        }

        profile = nextProfile
        self.enabled = enabled ?? self.enabled
        let nextTarget = (targetLang ?? self.targetLang).trimmingCharacters(in: .whitespacesAndNewlines)
        self.targetLang = nextTarget.isEmpty ? AIConstants.defaultTargetLang : nextTarget
        self.noThinking = noThinking ?? self.noThinking

        defaults.set(slot.id, forKey: PrefsKeys.aiEngine)
        defaults.set(endpoint, forKey: names.endpoint)
        defaults.set(model, forKey: names.model)
        defaults.set(self.enabled, forKey: PrefsKeys.aiEnabled)
        defaults.set(self.targetLang, forKey: PrefsKeys.aiTarget)
        defaults.set(self.noThinking, forKey: PrefsKeys.aiNoThinking)
    }

    func saveRules(enabled: Bool, text: String) {
        var normalized = TranslationRules.normalize(text)
        if normalized.utf16.count > TranslationRules.maxChars {
            normalized = String(normalized.prefix(TranslationRules.maxChars))
        }
        rules = normalized
        rulesEnabled = enabled && !normalized.isEmpty
        defaults.set(rules, forKey: PrefsKeys.translationRules)
        defaults.set(rulesEnabled, forKey: PrefsKeys.translationRulesEnabled)
    }
}
