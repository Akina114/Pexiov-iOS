import Combine
import Foundation
import PexiovCore

/// AI 翻译配置（对应 Android 原版 `data/AiTranslator.kt` 的 AiSettings）。
/// 地址 / 模型 / 目标语言放 UserDefaults；API Key 只存 Keychain，不进日志。
@MainActor
final class AiSettings: ObservableObject {
    static let shared = AiSettings()

    private let defaults = UserDefaults.standard

    @Published private(set) var enabled: Bool = false
    @Published private(set) var endpoint: String = AIConstants.defaultEndpoint
    @Published private(set) var apiKey: String = ""
    @Published private(set) var model: String = AIConstants.defaultModel
    @Published private(set) var targetLang: String = AIConstants.defaultTargetLang
    @Published private(set) var noThinking: Bool = true

    private init() {
        enabled = defaults.bool(forKey: PrefsKeys.aiEnabled)
        let storedEndpoint = defaults.string(forKey: PrefsKeys.aiEndpoint) ?? ""
        endpoint = storedEndpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? AIConstants.defaultEndpoint : storedEndpoint
        apiKey = KeychainStore.string(forKey: PrefsKeys.kcAiApiKey) ?? ""
        let storedModel = defaults.string(forKey: PrefsKeys.aiModel) ?? ""
        model = storedModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? AIConstants.defaultModel : storedModel
        let storedTarget = defaults.string(forKey: PrefsKeys.aiTarget) ?? ""
        targetLang = storedTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? AIConstants.defaultTargetLang : storedTarget
        if defaults.object(forKey: PrefsKeys.aiNoThinking) != nil {
            noThinking = defaults.bool(forKey: PrefsKeys.aiNoThinking)
        } else {
            noThinking = true
        }
    }

    func chatUrl() -> String {
        AiSettingsLogic.chatUrl(endpoint: endpoint)
    }

    func modelsUrl() -> String {
        AiSettingsLogic.modelsUrl(endpoint: endpoint)
    }

    var isReady: Bool {
        AiSettingsLogic.isReady(enabled: enabled, endpoint: endpoint, apiKey: apiKey, model: model)
    }

    func update(
        enabled: Bool? = nil,
        endpoint: String? = nil,
        apiKey: String? = nil,
        model: String? = nil,
        targetLang: String? = nil,
        noThinking: Bool? = nil
    ) {
        self.enabled = enabled ?? self.enabled
        let newEndpoint = endpoint ?? self.endpoint
        self.endpoint = newEndpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? AIConstants.defaultEndpoint : newEndpoint
        self.apiKey = apiKey ?? self.apiKey
        let newModel = model ?? self.model
        self.model = newModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? AIConstants.defaultModel : newModel
        let newTarget = targetLang ?? self.targetLang
        self.targetLang = newTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? AIConstants.defaultTargetLang : newTarget
        self.noThinking = noThinking ?? self.noThinking

        defaults.set(self.enabled, forKey: PrefsKeys.aiEnabled)
        defaults.set(self.endpoint, forKey: PrefsKeys.aiEndpoint)
        KeychainStore.set(self.apiKey, forKey: PrefsKeys.kcAiApiKey)
        defaults.set(self.model, forKey: PrefsKeys.aiModel)
        defaults.set(self.targetLang, forKey: PrefsKeys.aiTarget)
        defaults.set(self.noThinking, forKey: PrefsKeys.aiNoThinking)
    }
}
