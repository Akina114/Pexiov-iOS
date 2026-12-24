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
        if !ai.enabled { return I18n.f("已保存 {0} · 未启用", String(describing: ai.engineLabel)) }
        if !ai.isReady { return I18n.f("已保存 {0} · 配置未完成", String(describing: ai.engineLabel)) }
        return I18n.f("使用中 {0} · {1}", String(describing: ai.engineLabel), String(describing: ai.model))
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
                title: I18n.t("AI 翻译"),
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
            return I18n.t("获取模型使用当前服务的草稿。选择或填写模型 ID 后，点保存生效。")
        }
        if selectedSlot == .ollama {
            return I18n.t("先启动 Ollama 服务，再到模型页选择已安装的模型喵。")
        }
        return I18n.t("支持 OpenAI 兼容接口，Base URL 填到 /v1 即可；修改地址会清空草稿中的密钥。")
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
            ForEach(Array([I18n.t("配置"), I18n.t("模型")].enumerated()), id: \.offset) { index, label in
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
        SettingsGroup(title: I18n.t("翻译引擎")) {
            MenuRow(
                title: unsaved ? I18n.t("草稿 · 未保存") : I18n.t("当前服务"),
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
        SettingsGroup(title: I18n.t("连接配置")) {
            VStack(alignment: .leading, spacing: 12) {
                NexioTextField(
                    label: "Base URL",
                    text: Binding(
                        get: { draft.endpoint },
                        set: { drafts[selectedSlot] = draft.editEndpoint($0) }
                    ),
                    keyboardType: .URL
                )
                Text(engine.chatUrl.isEmpty ? I18n.t("请填写有效的服务地址") : "POST \(engine.chatUrl)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(.leading, 16)
                NexioTextField(
                    label: selectedSlot == .ollama ? I18n.t("API Key（可选）") : "API Key",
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
                    .accessibilityLabel(showKey ? I18n.t("隐藏 Key") : I18n.t("显示 Key"))
                }
                Text(I18n.t("修改地址会清空草稿中的密钥。测试与获取模型使用当前输入，保存后才切换服务。"))
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(.horizontal, 16)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    FlatTextButton(text: busy ? I18n.t("测试中…") : I18n.t("测试连接"), enabled: !busy) {
                        testConnection()
                    }
                    FlatTextButton(text: I18n.t("保存"), primary: true) {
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
        SettingsGroup(title: I18n.t("设置")) {
            SwitchRow(
                title: I18n.t("启用"),
                summary: I18n.t("语言和翻译规则各引擎共用，密钥分开保存喵"),
                isOn: Binding(get: { enabled }, set: { enabled = $0 })
            )
            .preferenceClip(.first)

            SwitchRow(
                title: I18n.t("不思考（更快）"),
                summary: I18n.t("请求服务关闭思考，具体效果取决于所选模型喵"),
                isOn: Binding(get: { noThinking }, set: { noThinking = $0 })
            )
            .preferenceClip(.middle)

            MenuRow(title: I18n.t("目标语言"), summary: I18n.t("译文使用的语言"), valueText: targetLang) {
                ForEach(targetLangs, id: \.self) { lang in
                    Button {
                        targetLang = lang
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
        SettingsGroup(title: I18n.t("翻译规则 · dsh-purge")) {
            SwitchRow(
                title: I18n.t("使用自定义提示词"),
                summary: I18n.t("开启并保存后，每批原文都会带上规则发给翻译服务，别写入密钥喵"),
                isOn: Binding(get: { rulesEnabled }, set: { rulesEnabled = $0 }),
                enabled: !importingRules && !rules.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )
            .preferenceClip(.first)

            VStack(alignment: .leading, spacing: 10) {
                Text(I18n.t("导入 prompt-inject.md 或 dsh-purge 的 /override JSON，也能直接写人名译法和语气偏好喵"))
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                ZStack(alignment: .topLeading) {
                    if rules.isEmpty {
                        Text(I18n.t("翻译提示词"))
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
                    FlatTextButton(text: importingRules ? I18n.t("读取中…") : I18n.t("导入文件"), enabled: !importingRules) {
                        showRulesImporter = true
                    }
                    FlatTextButton(text: rules.isEmpty ? I18n.t("填入示例") : I18n.t("清空"), enabled: !importingRules) {
                        rules = rules.isEmpty ? TranslationRules.example : ""
                        rulesEnabled = false
                    }
                }
                FlatTextButton(text: I18n.t("保存规则"), primary: true, enabled: !importingRules, fullWidth: true) {
                    saveRules()
                    message = rulesEnabled ? I18n.t("已保存并启用翻译规则") : I18n.t("已保存，翻译规则已关闭")
                }
            }
            .padding(16)
            .preferenceClip(.last)
        }
    }

    @ViewBuilder
    private var cacheGroup: some View {
        SettingsGroup(title: I18n.t("缓存")) {
            BasicRow(title: I18n.t("清除译文缓存"), summary: I18n.t("删除本机保存的小说译文缓存与翻译进度")) {
                AiTranslationCache.clearAll()
                message = I18n.t("已清除译文缓存")
            }
            .preferenceClip(.single)
        }
    }

    @ViewBuilder
    private var modelGroup: some View {
        SettingsGroup(title: I18n.t("模型")) {
            VStack(alignment: .leading, spacing: 12) {
                NexioTextField(
                    label: I18n.t("模型 ID"),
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
                    FlatTextButton(text: busy ? I18n.t("获取中…") : I18n.t("获取模型"), enabled: !busy) {
                        fetchModels()
                    }
                    FlatTextButton(text: I18n.t("保存"), primary: true) {
                        persist()
                    }
                }
                if showModels && !models.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(I18n.f("点一个填进去（共 {0} 个）", String(describing: models.count)))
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
            targetLang: targetLang,
            noThinking: noThinking
        )
        drafts[selectedSlot] = AiSettings.shared.profile
        if let error = AiSettings.shared.keychainError {
            message = error
            return
        }
        if !enabled {
            message = I18n.t("已保存，翻译未启用")
        } else if !AiSettings.shared.isReady {
            message = I18n.f("已保存，{0} 配置未完成", String(describing: selectedSlot.label))
        } else {
            message = I18n.f("已保存并启用{0}", String(describing: selectedSlot.label))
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
        message = I18n.f("正在测试 {0}…", String(describing: slot.label))
        Task {
            let result = await AiTranslator.shared.testConnection(engine: currentEngine)
            busy = false
            guard self.engine == currentEngine else { return }
            switch result {
            case .success(let preview):
                message = I18n.f("{0} 测试成功 · {1}", String(describing: slot.label), String(describing: String(preview.prefix(60))))
            case .failure(let failure):
                message = I18n.f("测试失败 · {0}", String(describing: failure.message))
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
        message = I18n.f("正在获取 {0} 的模型…", String(describing: slot.label))
        Task {
            let result = await AiTranslator.shared.fetchModels(engine: currentEngine)
            busy = false
            guard self.engine == currentEngine else { return }
            switch result {
            case .success(let list):
                withAnimation(.easeInOut(duration: 0.25)) {
                    models = list
                    showModels = !list.isEmpty
                    message = list.isEmpty ? I18n.t("接口没有返回模型") : nil
                }
            case .failure(let failure):
                message = I18n.f("获取失败 · {0}", String(describing: failure.message))
            }
        }
    }

    private func importRules(_ result: Result<[URL], Error>) {
        guard !importingRules else { return }
        switch result {
        case .failure:
            message = I18n.t("读取失败，请选择 UTF-8 的 Markdown、TXT 或规则 JSON")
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
                message = I18n.t("已导入草稿，确认后再启用并保存喵")
            } catch let error as TranslationRulesError {
                message = error.errorDescription ?? I18n.t("规则格式不正确")
            } catch {
                message = I18n.t("读取失败，请选择 UTF-8 的 Markdown、TXT 或规则 JSON")
            }
        }
    }
}
