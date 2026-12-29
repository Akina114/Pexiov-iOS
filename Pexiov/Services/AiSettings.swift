import Combine
import Foundation
import PexiovCore

/// AI 翻译配置（对应 Android 原版 `data/AiSettings.kt`）：
/// 三个引擎槽位各自保存地址 / 模型 / Key；语言与翻译规则共用；Key 只存 Keychain。
@MainActor
final class AiSettings: ObservableObject {
    static let shared = AiSettings()

    private let defaults: UserDefaults
    private let languageSettings: LanguageSettings
    private var storedTargetLang: String?
    nonisolated(unsafe) private var languageObserver: NSObjectProtocol?

    @Published private(set) var profile = EngineProfile(slot: .primary)
    @Published private(set) var enabled: Bool = false
    @Published private(set) var targetLang: String = AIConstants.defaultTargetLang
    @Published private(set) var noThinking: Bool = true
    @Published private(set) var rulesEnabled: Bool = false
    @Published private(set) var rules: String = ""
    /// 最近一次保存 API Key 到 Keychain 失败时的用户可见提示。
    @Published private(set) var keychainError: String?

    init(
        defaults: UserDefaults = .standard,
        languageSettings: LanguageSettings = .shared
    ) {
        self.defaults = defaults
        self.languageSettings = languageSettings
        enabled = defaults.bool(forKey: PrefsKeys.aiEnabled)
        profile = loadProfile(EngineSlot.fromId(defaults.string(forKey: PrefsKeys.aiEngine)))
        let rawTarget = (defaults.string(forKey: PrefsKeys.aiTarget) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        storedTargetLang = rawTarget.isEmpty ? nil : rawTarget
        targetLang = storedTargetLang ?? languageSettings.safeResolved.defaultAITargetLang
        if defaults.object(forKey: PrefsKeys.aiNoThinking) != nil {
            noThinking = defaults.bool(forKey: PrefsKeys.aiNoThinking)
        } else {
            noThinking = true
        }
        rules = TranslationRules.normalize(defaults.string(forKey: PrefsKeys.translationRules) ?? "")
        rulesEnabled = defaults.bool(forKey: PrefsKeys.translationRulesEnabled) && !rules.isEmpty
        languageObserver = NotificationCenter.default.addObserver(
            forName: LanguageSettings.didChangeNotification,
            object: languageSettings,
            queue: nil
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.refreshDefaultTargetLang()
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.refreshDefaultTargetLang()
                }
            }
        }
    }

    deinit {
        if let languageObserver {
            NotificationCenter.default.removeObserver(languageObserver)
        }
    }

    /// 是否已由用户显式持久化过目标语言；为 `false` 时跟随当前应用语言动态更新。
    var hasExplicitTargetLang: Bool {
        storedTargetLang != nil
    }

    private func refreshDefaultTargetLang() {
        guard storedTargetLang == nil else { return }
        let next = languageSettings.safeResolved.defaultAITargetLang
        if targetLang != next {
            targetLang = next
        }
    }

    /// 仅在显式传入 `targetLang` 时更新并持久化；传入 `nil` 保留现状（未显式设置则继续跟随应用语言）。
    func applyTargetLang(_ targetLang: String?) {
        if let targetLang {
            let trimmed = targetLang.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                storedTargetLang = nil
                defaults.removeObject(forKey: PrefsKeys.aiTarget)
            } else {
                storedTargetLang = trimmed
                defaults.set(trimmed, forKey: PrefsKeys.aiTarget)
            }
            self.targetLang = storedTargetLang ?? languageSettings.safeResolved.defaultAITargetLang
        } else if storedTargetLang == nil {
            self.targetLang = languageSettings.safeResolved.defaultAITargetLang
        }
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
                keychainError = L10n.settingsFailedToSaveApiKey
                return
            }
        }

        profile = nextProfile
        self.enabled = enabled ?? self.enabled
        applyTargetLang(targetLang)
        self.noThinking = noThinking ?? self.noThinking

        defaults.set(slot.id, forKey: PrefsKeys.aiEngine)
        defaults.set(endpoint, forKey: names.endpoint)
        defaults.set(model, forKey: names.model)
        defaults.set(self.enabled, forKey: PrefsKeys.aiEnabled)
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
