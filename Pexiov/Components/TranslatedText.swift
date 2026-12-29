import SwiftUI
import PexiovCore

/// 简介类短文本的翻译状态（小说简介、插画简介、画师留言共用）。
/// 译文缓存复用 `TagAbstractTranslation`：按「语言 + 原文」摘要存，原文变了自然失效。
@MainActor
final class TranslatedTextModel: ObservableObject {
    let original: String
    let language: String
    let official: String?

    @Published var translated: String?
    @Published var loading = false
    @Published var showingTranslation = false

    init(original: String, language: String? = nil, official: String? = nil) {
        self.original = original
        self.language = language ?? AiSettings.shared.targetLang
        self.official = official
    }

    var hasTranslation: Bool {
        !(translated ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var text: String {
        showingTranslation ? (translated ?? original) : original
    }

    var label: String {
        if loading { return L10n.commonTranslating }
        guard hasTranslation else { return L10n.commonTranslate }
        return showingTranslation ? L10n.commonOriginal3 : L10n.commonTranslation
    }

    func loadCached() {
        guard !original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let official = official?.trimmingCharacters(in: .whitespacesAndNewlines),
           !official.isEmpty, official != original {
            translated = official
            return
        }
        if let cached = TagAbstractTranslation.cached(text: original, language: language) {
            translated = cached
        }
    }

    @discardableResult
    func translate() async -> Bool {
        guard !loading else { return false }
        guard !original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if hasTranslation {
            showingTranslation.toggle()
            return true
        }
        loading = true
        defer { loading = false }
        if let result = await TagAbstractTranslation.translate(text: original, language: language, official: official),
           !result.isEmpty {
            translated = result
            showingTranslation = true
            return true
        }
        return false
    }

    func toggle() {
        guard hasTranslation else { return }
        showingTranslation.toggle()
    }
}

/// 小号翻译胶囊：未翻显示「翻译」，翻好显示「看译文 / 看原文」，翻译中显示「翻译中…」。
@MainActor
struct TranslatePill: View {
    @ObservedObject var model: TranslatedTextModel
    var onUnavailable: () -> Void = {}

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            if model.hasTranslation {
                model.toggle()
            } else {
                Task {
                    if !(await model.translate()) {
                        onUnavailable()
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "character.bubble")
                    .font(.system(size: 11, weight: .medium))
                Text(model.label)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(colors.primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule(style: .continuous).fill(colors.primary.opacity(0.10)))
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(model.loading)
    }
}
