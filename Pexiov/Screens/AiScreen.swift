import SwiftUI
import UniformTypeIdentifiers
import PexiovCore

/// AI 翻译设置二级页（对应原版 `AiScreen.kt`）：
/// 多引擎槽位（兼容服务 1 / 2 / Ollama）、Base URL / Key / 模型、测试连接、自定义翻译规则与模型列表。
@MainActor
struct AiScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var ai = AiSettings.shared

    @State private var enabled: Bool
    @State private var selectedSlot: EngineSlot
    @State private var drafts: [EngineSlot: EngineProfile]
    @State private var targetLang: String
    @State private var targetLangEdited = false
    @State private var noThinking: Bool
    @State private var rules: String
    @State private var rulesEnabled: Bool
    @State private var showKey = false
    @State private var tab = 0
    @State private var models: [String] = []
    @State private var busy = false
    @State private var message: String?
    @State private var showModels = false
    @State private var showRulesImporter = false
    @State private var importingRules = false
    @State private var scrollOffset: CGFloat = 0

    private let targetLangs = ["简体中文", "繁體中文", "English", "日本語"]

    init() {
        let settings = AiSettings.shared
        _enabled = State(initialValue: settings.enabled)
        _selectedSlot = State(initialValue: settings.profile.slot)
        _drafts = State(initialValue: [settings.profile.slot: settings.profile])
        _targetLang = State(initialValue: settings.targetLang)
        _noThinking = State(initialValue: settings.noThinking)
        _rules = State(initialValue: settings.rules)
        _rulesEnabled = State(initialValue: settings.rulesEnabled)
    }

    private var draft: EngineProfile {
        drafts[selectedSlot] ?? ai.loadProfile(selectedSlot)
    }

    private var engine: TranslationEngine {
        draft.engine(noThinking: noThinking)
    }

    private var unsaved: Bool {
        draft != ai.profile || enabled != ai.enabled || targetLang != ai.targetLang
            || noThinking != ai.noThinking || rulesEnabled != ai.rulesEnabled || rules != ai.rules
    }

    private var savedStatus: String {
        if !ai.enabled { return L10n.aiSavedDisabled(String(describing: ai.engineLabel)) }
        if !ai.isReady { return L10n.aiSavedSetupIncomplete(String(describing: ai.engineLabel)) }
        return L10n.aiUsing(String(describing: ai.engineLabel), String(describing: ai.model))
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    VStack(alignment: .leading, spacing: 12) {
                        tabSwitcher
                        engineGroup
                        if tab == 0 {
                            connectionGroup
                            settingsGroup
                            rulesGroup
                            cacheGroup
                        } else {
                            modelGroup
                        }
                        if let message {
                            Text(message)
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .fixedSize(horizontal: false, vertical: true)
                                .transition(.opacity)
                        }
                        Text(footerHint)
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineSpacing(3)
                        Spacer().frame(height: 24)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                }
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: L10n.commonAiTranslate,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .animation(.easeInOut(duration: 0.22), value: message)
        .animation(.easeInOut(duration: 0.25), value: showModels)
        .fileImporter(
            isPresented: $showRulesImporter,
            allowedContentTypes: allowedRuleTypes,
            allowsMultipleSelection: false
        ) { result in
            importRules(result)
        }
        .onChange(of: rules) { _, newValue in
            if newValue.utf16.count > TranslationRules.maxChars {
                rules = String(newValue.prefix(TranslationRules.maxChars))
            }
            if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                rulesEnabled = false
            }
        }
    }

    private var allowedRuleTypes: [UTType] {
        var types: [UTType] = [.plainText, .json, .data]
        if let markdown = UTType(filenameExtension: "md") { types.append(markdown) }
        if let txt = UTType(filenameExtension: "txt") { types.append(txt) }
        return types
    }

    private var footerHint: String {
        if tab == 1 {
            return L10n.aiModelFetchingUsesTheCurrent
        }
        if selectedSlot == .ollama {
            return L10n.aiStartTheOllamaServiceFirst
        }
        return L10n.aiSupportsOpenaiCompatibleApisSet
    }

    private var keyBinding: Binding<String> {
        Binding(
            get: {
                if showKey { return draft.apiKey }
                return String(repeating: "•", count: min(draft.apiKey.count, 24))
            },
            set: { newValue in
                guard showKey else { return }
                var copy = draft
                copy.apiKey = newValue
                drafts[selectedSlot] = copy
            }
        )
    }

    @ViewBuilder
    private var tabSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(Array([L10n.aiConfigure, L10n.aiModels].enumerated()), id: \.offset) { index, label in
                let selected = tab == index
                Button {
                    Haptics.shared.impact(.light)
                    tab = index
                } label: {
                    Text(label)
                        .font(.system(size: 14))
                        .foregroundStyle(selected ? colors.onSurface : colors.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(selected ? colors.card : Color.clear)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(colors.onSurface.opacity(0.06))
        )
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var engineGroup: some View {
        SettingsGroup(title: L10n.aiTranslationEngine) {
            MenuRow(
                title: unsaved ? L10n.aiDraftUnsaved : L10n.aiCurrentService,
                summary: savedStatus,
                valueText: selectedSlot.label
            ) {
                ForEach(EngineSlot.allCases, id: \.self) { slot in
                    Button {
                        if drafts[slot] == nil {
                            drafts[slot] = ai.loadProfile(slot)
                        }
                        selectedSlot = slot
                        showKey = false
                        models = []
                        showModels = false
                        message = nil
                    } label: {
                        if slot == selectedSlot {
                            Label(slot.label, systemImage: "checkmark")
                        } else {
                            Text(slot.label)
                        }
                    }
                }
            }
            .preferenceClip(.single)
        }
    }

    @ViewBuilder
    private var connectionGroup: some View {
        SettingsGroup(title: L10n.aiConnection) {
            VStack(alignment: .leading, spacing: 12) {
                NexioTextField(
                    label: "Base URL",
                    text: Binding(
                        get: { draft.endpoint },
                        set: { drafts[selectedSlot] = draft.editEndpoint($0) }
                    ),
                    keyboardType: .URL
                )
                Text(engine.chatUrl.isEmpty ? L10n.commonEnterAValidServiceUrl : "POST \(engine.chatUrl)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(.leading, 16)
                NexioTextField(
                    label: selectedSlot == .ollama ? L10n.aiApiKeyOptional : "API Key",
                    text: keyBinding,
                    readOnly: !showKey,
                    keyboardType: .asciiCapable
                ) {
                    Button {
                        showKey.toggle()
                    } label: {
                        Image(systemName: showKey ? "eye" : "eye.slash")
                            .font(.system(size: 16))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showKey ? L10n.aiHideKey : L10n.aiShowKey)
                }
                Text(L10n.aiChangingTheUrlClearsThe)
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(.horizontal, 16)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    FlatTextButton(text: busy ? L10n.aiTesting2 : L10n.aiTestConnection, enabled: !busy) {
                        testConnection()
                    }
                    FlatTextButton(text: L10n.aiSave, primary: true) {
                        persist()
                        saveRules()
                    }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private var settingsGroup: some View {
        SettingsGroup(title: L10n.commonSettings) {
            SwitchRow(
                title: L10n.aiEnable,
                summary: L10n.aiLanguageAndTranslationRulesAre,
                isOn: Binding(get: { enabled }, set: { enabled = $0 })
            )
            .preferenceClip(.first)

            SwitchRow(
                title: L10n.aiNoThinkingFaster,
                summary: L10n.aiAskTheServiceToTurn,
                isOn: Binding(get: { noThinking }, set: { noThinking = $0 })
            )
            .preferenceClip(.middle)

            MenuRow(title: L10n.aiTargetLanguage, summary: L10n.aiLanguageUsedForTranslations, valueText: targetLang) {
                ForEach(targetLangs, id: \.self) { lang in
                    Button {
                        targetLang = lang
                        targetLangEdited = true
                    } label: {
                        if lang == targetLang {
                            Label(lang, systemImage: "checkmark")
                        } else {
                            Text(lang)
                        }
                    }
                }
            }
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var rulesGroup: some View {
        SettingsGroup(title: L10n.aiTranslationRulesDshPurge) {
            SwitchRow(
                title: L10n.aiUseCustomPrompts,
                summary: L10n.aiOnceEnabledAndSavedEach,
                isOn: Binding(get: { rulesEnabled }, set: { rulesEnabled = $0 }),
                enabled: !importingRules && !rules.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )
            .preferenceClip(.first)

            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.aiImportPromptInjectMdOr)
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                ZStack(alignment: .topLeading) {
                    if rules.isEmpty {
                        Text(L10n.aiTranslationPrompt)
                            .font(.system(size: 14))
                            .foregroundStyle(colors.onSurfaceVariant.opacity(0.6))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                    }
                    TextEditor(text: $rules)
                        .font(.system(size: 14))
                        .foregroundStyle(colors.onSurface)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 110, maxHeight: 190)
                        .disabled(importingRules)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(colors.surfaceContainer)
                )
                Text("\(rules.utf16.count) / \(TranslationRules.maxChars)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                HStack(spacing: 8) {
                    FlatTextButton(text: importingRules ? L10n.aiReading : L10n.aiImportFile, enabled: !importingRules) {
                        showRulesImporter = true
                    }
                    FlatTextButton(text: rules.isEmpty ? L10n.aiInsertExample : L10n.commonClear, enabled: !importingRules) {
                        rules = rules.isEmpty ? TranslationRules.example : ""
                        rulesEnabled = false
                    }
                }
                FlatTextButton(text: L10n.aiSaveRules, primary: true, enabled: !importingRules, fullWidth: true) {
                    saveRules()
                    message = rulesEnabled ? L10n.aiSavedAndEnabledTranslationRules : L10n.aiSavedTranslationRulesAreOff
                }
            }
            .padding(16)
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var cacheGroup: some View {
        SettingsGroup(title: L10n.aiCache) {
            BasicRow(title: L10n.aiClearTranslationCache, summary: L10n.aiDeleteCachedNovelTranslationsAnd) {
                AiTranslationCache.clearAll()
                message = L10n.aiTranslationCacheCleared
            }
            .preferenceClip(.single)
        }
    }

    @ViewBuilder
    private var modelGroup: some View {
        SettingsGroup(title: L10n.aiModels) {
            VStack(alignment: .leading, spacing: 12) {
                NexioTextField(
                    label: L10n.aiModelId,
                    text: Binding(
                        get: { draft.model },
                        set: { newValue in
                            var copy = draft
                            copy.model = newValue
                            drafts[selectedSlot] = copy
                        }
                    )
                )
                HStack(spacing: 12) {
                    FlatTextButton(text: busy ? L10n.aiFetching : L10n.aiFetchModels, enabled: !busy) {
                        fetchModels()
                    }
                    FlatTextButton(text: L10n.aiSave, primary: true) {
                        persist()
                    }
                }
                if showModels && !models.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.aiTapOneToFillIt(String(describing: models.count)))
                            .font(.system(size: 10.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                        ForEach(Array(models.prefix(40)), id: \.self) { name in
                            Button {
                                var copy = draft
                                copy.model = name
                                drafts[selectedSlot] = copy
                                showModels = false
                            } label: {
                                Text(name)
                                    .font(.system(size: 12))
                                    .foregroundStyle(name == draft.model ? colors.primary : colors.onSurface)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 6)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(16)
        }
    }

    private func persist() {
        let currentDraft = draft
        AiSettings.shared.update(
            enabled: enabled,
            draft: currentDraft,
            targetLang: targetLangEdited ? targetLang : nil,
            noThinking: noThinking
        )
        drafts[selectedSlot] = AiSettings.shared.profile
        if let error = AiSettings.shared.keychainError {
            message = error
            return
        }
        targetLangEdited = false
        targetLang = AiSettings.shared.targetLang
        if !enabled {
            message = L10n.aiSavedTranslationIsOff
        } else if !AiSettings.shared.isReady {
            message = L10n.aiSavedSetupIncomplete2(String(describing: selectedSlot.label))
        } else {
            message = L10n.aiSavedAndEnabled(String(describing: selectedSlot.label))
        }
    }

    private func saveRules() {
        AiSettings.shared.saveRules(enabled: rulesEnabled, text: rules)
        rules = AiSettings.shared.rules
        rulesEnabled = AiSettings.shared.rulesEnabled
    }

    private func testConnection() {
        guard !busy else { return }
        let currentEngine = engine
        let slot = selectedSlot
        busy = true
        message = L10n.aiTesting(String(describing: slot.label))
        Task {
            let result = await AiTranslator.shared.testConnection(engine: currentEngine)
            busy = false
            guard self.engine == currentEngine else { return }
            switch result {
            case .success(let preview):
                message = L10n.aiTestSucceeded(String(describing: slot.label), String(describing: String(preview.prefix(60))))
            case .failure(let failure):
                message = L10n.aiTestFailed(String(describing: failure.message))
            }
        }
    }

    private func fetchModels() {
        guard !busy else { return }
        let currentEngine = engine
        let slot = selectedSlot
        busy = true
        models = []
        showModels = false
        message = L10n.aiFetchingModelsFor(String(describing: slot.label))
        Task {
            let result = await AiTranslator.shared.fetchModels(engine: currentEngine)
            busy = false
            guard self.engine == currentEngine else { return }
            switch result {
            case .success(let list):
                withAnimation(.easeInOut(duration: 0.25)) {
                    models = list
                    showModels = !list.isEmpty
                    message = list.isEmpty ? L10n.aiTheApiReturnedNoModels : nil
                }
            case .failure(let failure):
                message = L10n.aiFetchFailed(String(describing: failure.message))
            }
        }
    }

    private func importRules(_ result: Result<[URL], Error>) {
        guard !importingRules else { return }
        switch result {
        case .failure:
            message = L10n.aiCouldnTReadTheFile
        case .success(let urls):
            guard let url = urls.first else { return }
            importingRules = true
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
                importingRules = false
            }
            do {
                let data = try Data(contentsOf: url)
                let text = try TranslationRules.read(data: data)
                rules = text
                rulesEnabled = false
                message = L10n.aiDraftImportedReviewThenEnable
            } catch let error as TranslationRulesError {
                message = error.errorDescription ?? L10n.aiInvalidRulesFormat
            } catch {
                message = L10n.aiCouldnTReadTheFile
            }
        }
    }
}
