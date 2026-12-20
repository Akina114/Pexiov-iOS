import SwiftUI
import UIKit
import PexiovCore

/// AI 翻译设置二级页（对应原版 `AiScreen.kt`）：
/// 「配置 / 模型」两档分段；Base URL / API Key（默认掩码，眼睛切换）/ 测试连接 / 保存；
/// 启用、不思考、目标语言；模型 ID + 获取模型列表（前 40 个点选填入）。
@MainActor
struct AiScreen: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors

    @State private var enabled = AiSettings.shared.enabled
    @State private var endpoint = AiSettings.shared.endpoint
    @State private var apiKey = AiSettings.shared.apiKey
    @State private var model = AiSettings.shared.model
    @State private var targetLang = AiSettings.shared.targetLang
    @State private var noThinking = AiSettings.shared.noThinking
    @State private var showKey = false
    @State private var tab = 0
    @State private var models: [String] = []
    @State private var fetching = false
    @State private var message: String?
    @State private var showModels = false
    @State private var scrollOffset: CGFloat = 0

    private let targetLangs = ["简体中文", "繁體中文", "English", "日本語"]

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    VStack(alignment: .leading, spacing: 12) {
                        tabSwitcher
                        if tab == 0 {
                            connectionGroup
                            settingsGroup
                            cacheGroup
                        } else {
                            modelGroup
                        }
                        if let message {
                            Text(message)
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .transition(.opacity)
                        }
                        Text("说明：走 OpenAI 兼容的 /chat/completions；Base URL 填到 /v1 即可，自动补 /chat/completions。")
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
                title: "AI 翻译",
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() }
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .animation(.easeInOut(duration: 0.22), value: message)
        .animation(.easeInOut(duration: 0.25), value: showModels)
    }

    private var keyBinding: Binding<String> {
        if showKey {
            return $apiKey
        }
        return Binding(
            get: { String(repeating: "•", count: min(apiKey.count, 24)) },
            set: { _ in }
        )
    }

    @ViewBuilder
    private var tabSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(Array(["配置", "模型"].enumerated()), id: \.offset) { index, label in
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
    private var connectionGroup: some View {
        SettingsGroup(title: "连接配置") {
            VStack(alignment: .leading, spacing: 12) {
                NexioTextField(label: "Base URL", text: $endpoint, keyboardType: .URL)
                Text("POST \(AiSettingsLogic.chatUrl(endpoint: endpoint))")
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(.leading, 16)
                NexioTextField(label: "API Key", text: keyBinding, readOnly: !showKey, keyboardType: .asciiCapable) {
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
                    .accessibilityLabel(showKey ? "隐藏 Key" : "显示 Key")
                }
                HStack(spacing: 12) {
                    FlatTextButton(text: "测试连接") {
                        testConnection()
                    }
                    FlatTextButton(text: "保存", primary: true) {
                        persist()
                        message = "已保存"
                    }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private var settingsGroup: some View {
        SettingsGroup(title: "设置") {
            SwitchRow(
                title: "启用",
                summary: "小说页可整篇翻译；Key 只存本机",
                isOn: Binding(get: { enabled }, set: { enabled = $0 })
            )
            .preferenceClip(.first)

            SwitchRow(
                title: "不思考（更快）",
                summary: "给推理模型带 enable_thinking=false，只输出译文",
                isOn: Binding(get: { noThinking }, set: { noThinking = $0 })
            )
            .preferenceClip(.middle)

            MenuRow(title: "目标语言", summary: "译文使用的语言") {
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
    private var cacheGroup: some View {
        SettingsGroup(title: "缓存") {
            BasicRow(title: "清除译文缓存", summary: "删除本机保存的小说译文缓存") {
                AiTranslationCache.clearAll()
                message = "已清除译文缓存"
            }
            .preferenceClip(.single)
        }
    }

    @ViewBuilder
    private var modelGroup: some View {
        SettingsGroup(title: "模型") {
            VStack(alignment: .leading, spacing: 12) {
                NexioTextField(label: "模型 ID", text: $model)
                HStack(spacing: 12) {
                    FlatTextButton(text: fetching ? "获取中…" : "获取模型", enabled: !fetching) {
                        fetchModels()
                    }
                    FlatTextButton(text: "保存", primary: true) {
                        persist()
                        message = "已保存"
                    }
                }
                if showModels && !models.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("点一个填进去（共 \(models.count) 个）")
                            .font(.system(size: 10.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                        ForEach(Array(models.prefix(40)), id: \.self) { name in
                            Button {
                                model = name
                                showModels = false
                            } label: {
                                Text(name)
                                    .font(.system(size: 12))
                                    .foregroundStyle(name == model ? colors.primary : colors.onSurface)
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
        AiSettings.shared.update(
            enabled: enabled,
            endpoint: endpoint,
            apiKey: apiKey,
            model: model,
            targetLang: targetLang,
            noThinking: noThinking
        )
    }

    private func testConnection() {
        persist()
        message = "测试中…"
        Task {
            let result = await AiTranslator.shared.translateNovel("こんにちは、世界。")
            switch result {
            case .success(let paragraphs):
                let preview = String(paragraphs.joined(separator: " ").prefix(60))
                message = "连通正常：\(preview)"
            case .failure(let error):
                let msg = (error as? PixivError)?.message ?? error.localizedDescription
                message = "失败：\(msg)"
            }
        }
    }

    private func fetchModels() {
        if apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            message = "先填 API Key"
            return
        }
        fetching = true
        message = nil
        // 让接口地址与 Key 立即生效，避免用旧配置去请求
        AiSettings.shared.update(endpoint: endpoint, apiKey: apiKey)
        Task {
            let result = await AiTranslator.shared.fetchModels()
            fetching = false
            switch result {
            case .success(let list):
                withAnimation(.easeInOut(duration: 0.25)) {
                    models = list
                    showModels = !list.isEmpty
                    message = list.isEmpty ? "接口没有返回模型" : nil
                }
            case .failure(let error):
                let msg = (error as? PixivError)?.message ?? error.localizedDescription
                message = "获取失败：\(msg)"
            }
        }
    }
}
