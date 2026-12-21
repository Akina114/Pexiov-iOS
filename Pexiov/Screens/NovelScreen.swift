import SwiftUI
import UIKit
import PexiovCore

/// 小说阅读页（对应原版 `NovelScreen.kt`）：
/// 固定一行顶栏（返回 / 标题 / 保存 txt）；信息卡（作者行 + 复制全文）；AI 整篇翻译（原文 / 译文切换、缓存、进度条）；正文段落。
@MainActor
struct NovelScreen: View {
    let novel: Novel

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var ai = AiSettings.shared

    @State private var detail: Novel?
    @State private var error: String?
    @State private var hint: String?
    @State private var translating = false
    @State private var translateProgress = ""
    @State private var translateRatio: CGFloat = 0
    @State private var translated: [String]?
    @State private var showingTranslation = false
    @State private var scrollOffset: CGFloat = 0
    @State private var historySession: HistoryEntry?
    @State private var latestProgress: NovelProgress?
    @State private var progressSaveTask: Task<Void, Never>?
    @State private var restoredProgress = false
    @StateObject private var toast = ToastPresenter()

    private let repository = PixivRepository.shared

    private var shown: Novel { detail ?? novel }

    private var paragraphs: [String] {
        guard let content = detail?.content else { return [] }
        return content.split(separator: "\n", omittingEmptySubsequences: false)
            .map { trimEnd(String($0)) }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private var shownParagraphs: [String] {
        if showingTranslation, let translated, !translated.isEmpty {
            return translated
        }
        return paragraphs
    }

    private var authorMeta: String {
        var meta = ""
        if !shown.charLabel.isEmpty { meta += "\(shown.charLabel) · " }
        if shown.readMinutes > 0 { meta += "约 \(shown.readMinutes) 分钟 · " }
        meta += "PID \(shown.id)"
        return meta
    }

    private var aiButtonText: String {
        if translated == nil { return "AI 翻译" }
        return showingTranslation ? "看原文" : "看译文"
    }

    private var aiStatusText: String? {
        if translating {
            return translateProgress.isEmpty ? "翻译中…" : translateProgress
        }
        if translated != nil {
            return showingTranslation ? "译文 · 已缓存" : "原文"
        }
        if !ai.isReady { return "未配置" }
        return nil
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ScrollOffsetReporter()

                        infoCard

                        if let sid = shown.seriesId, sid > 0 {
                            FlatTextButton(text: "系列目录与追更", fullWidth: true) {
                                router.push(.series(SeriesRef(id: sid, title: shown.seriesTitle ?? "", novel: true)))
                            }
                        }

                        if detail != nil {
                            aiCard
                                .transition(.opacity)
                        }

                        if translating {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(colors.primary.opacity(0.15))
                                    Capsule()
                                        .fill(colors.primary)
                                        .frame(width: max(4, geo.size.width * min(max(translateRatio, 0), 1)))
                                }
                            }
                            .frame(height: 4)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                        }

                        if detail == nil && error == nil {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 48)
                                .transition(.opacity)
                        }

                        if let error {
                            Text(error)
                                .font(.system(size: 14))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .transition(.opacity)
                        }

                        ForEach(Array(shownParagraphs.enumerated()), id: \.offset) { index, paragraph in
                            Text(paragraph)
                                .font(.system(size: 16))
                                .foregroundStyle(colors.onSurface)
                                .lineSpacing(8)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .transition(.opacity)
                                .id(index)
                                .background(
                                    GeometryReader { geo in
                                        Color.clear.preference(
                                            key: NovelParagraphFrameKey.self,
                                            value: [index: geo.frame(in: .named("novelScroll"))]
                                        )
                                    }
                                )
                            if index == shownParagraphs.count - 1 {
                                Text("— 完 —")
                                    .font(.system(size: 12))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 8)
                                    .transition(.opacity)
                            }
                        }

                        if let hint {
                            Text(hint)
                                .font(.system(size: 12))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }

                        Spacer().frame(height: 24)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                }
                .coordinateSpace(name: "novelScroll")
                .trackScrollOffset { scrollOffset = $0 }
                .onPreferenceChange(NovelParagraphFrameKey.self) { frames in
                    updateNovelProgress(frames: frames)
                }
                .task(id: detail?.id) {
                    guard !restoredProgress else { return }
                    guard detail != nil else { return }
                    guard let saved = historySession?.progress,
                          let index = saved.resolve(lines: paragraphs) else {
                        restoredProgress = true
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(120))
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(index, anchor: .top)
                    }
                    restoredProgress = true
                }
                .onDisappear {
                    progressSaveTask?.cancel()
                    if let latestProgress {
                        HistoryStore.shared.saveNovel(session: historySession, progress: latestProgress)
                    }
                }
            }

            DetailTopBar(
                title: shown.title,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    GlassIconButton(systemName: "arrow.down.to.line", label: "保存为 txt") {
                        saveTxt()
                    }
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .modifier(ToastOverlay(presenter: toast))
        .task(id: novel.id) {
            let entry = HistoryStore.shared.openNovel(novel)
            historySession = entry
            let loaded = await repository.novelDetail(id: novel.id)
            withAnimation(.easeOut(duration: 0.2)) {
                if let loaded {
                    detail = loaded
                } else {
                    error = ErrorText.of(message: "加载失败")
                }
            }
            if let seriesId = loaded?.seriesId ?? novel.seriesId, seriesId > 0 {
                SeriesStore.shared.markRead(
                    ref: SeriesRef(
                        id: seriesId,
                        title: loaded?.seriesTitle ?? novel.seriesTitle ?? "",
                        novel: true
                    ),
                    workId: novel.id
                )
            }
        }
        .task(id: "\(novel.id)-\(ai.targetLang)") {
            if let cached = AiTranslationCache.load(novelId: novel.id, lang: ai.targetLang) {
                translated = cached
                showingTranslation = true
            }
        }
    }

    // MARK: - 卡片

    @ViewBuilder
    private var infoCard: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(shown.title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                    AuthorRow(
                        userName: shown.userName,
                        userId: shown.userId,
                        meta: authorMeta,
                        onOpenUser: { router.push(.user($0)) }
                    )
                    if let series = shown.seriesTitle {
                        Text("系列：\(series)" + (shown.seriesOrder.map { " · 第 \($0) 话" } ?? ""))
                            .font(.system(size: 10.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                    if !shown.tags.isEmpty {
                        Text(shown.tags.map { "#\($0)" }.joined(separator: "  "))
                            .font(.system(size: 10.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                }
                .padding(16)
                .padding(.trailing, 44)
                .frame(maxWidth: .infinity, alignment: .leading)

                // 卡片右上角：复制全文（普通圆钮，不用玻璃控件）
                Button {
                    UIPasteboard.general.string = detail?.content ?? ""
                    hint = "已复制到剪贴板"
                    toast.show("已复制全文")
                    Haptics.shared.impact(.light)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 15))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(colors.onSurface.opacity(0.05)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(8)
                .accessibilityLabel("复制全文")
            }
        }
    }

    @ViewBuilder
    private var aiCard: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            HStack(spacing: 8) {
                FlatTextButton(
                    text: aiButtonText,
                    primary: true,
                    enabled: !translating
                ) {
                    Haptics.shared.impact(.light)
                    if translated != nil {
                        showingTranslation.toggle()
                    } else if !ai.isReady {
                        hint = "先到 AI 翻译页里启用并填 Key"
                        toast.show("先配置 AI 翻译")
                        router.push(.aiSettings)
                    } else {
                        startTranslation()
                    }
                }
                Spacer(minLength: 0)
                if let status = aiStatusText {
                    Text(status)
                        .font(.system(size: 10.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    // MARK: - 阅读进度

    /// 根据可见段落帧计算当前阅读进度并延迟落盘（只在原文状态记录）。
    private func updateNovelProgress(frames: [Int: CGRect]) {
        guard !showingTranslation, let session = historySession, !paragraphs.isEmpty, !frames.isEmpty else { return }
        let visible = frames.filter { $0.value.maxY > 1 }
        guard let best = visible.min(by: { abs($0.value.minY) < abs($1.value.minY) }) else { return }
        let index = best.key
        guard paragraphs.indices.contains(index) else { return }
        let height = Int(best.value.height.rounded())
        let offset = Int(min(max(-best.value.minY, 0), max(0, best.value.height - 1)).rounded())
        guard let progress = NovelProgress.capture(lines: paragraphs, index: index, offset: offset, height: height),
              progress != latestProgress else { return }
        latestProgress = progress
        progressSaveTask?.cancel()
        progressSaveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            HistoryStore.shared.saveNovel(session: session, progress: progress)
        }
    }

    // MARK: - 动作

    private func startTranslation() {
        guard let content = detail?.content else { return }
        translating = true
        translateProgress = "翻译中…"
        translateRatio = 0
        let novelId = novel.id
        let lang = ai.targetLang
        Task {
            let result = await AiTranslator.shared.translateNovel(content) { done, total in
                translateProgress = "翻译中 \(done)/\(total)"
                translateRatio = total > 0 ? CGFloat(done) / CGFloat(total) : 0
            }
            translating = false
            switch result {
            case .success(let list):
                if !list.isEmpty {
                    translated = list
                    showingTranslation = true
                    AiTranslationCache.save(novelId: novelId, lang: lang, paragraphs: list)
                    hint = "已翻译并缓存"
                } else {
                    hint = "翻译失败：响应里没有译文"
                }
            case .failure(let error):
                let message = (error as? PixivError)?.message ?? error.localizedDescription
                hint = "翻译失败：\(message)"
            }
        }
    }

    private func saveTxt() {
        guard let content = detail?.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            hint = "正文还没加载好"
            toast.show("正文还没加载好")
            return
        }
        hint = "保存中…"
        toast.show("开始保存…")
        let snapshot = shown
        Task {
            var text = ""
            text += snapshot.title + "\n"
            text += snapshot.userName + "\n"
            if let series = snapshot.seriesTitle {
                text += "系列：\(series)\n"
            }
            text += "PID \(snapshot.id)\n\n"
            text += content
            let result = await NovelSaver.saveText(fileName: "pixiv_novel_\(snapshot.id).txt", text: text)
            switch result {
            case .success:
                hint = "已保存到 文件 App › Pexiov › NexioPixiv"
            case .failure(let error):
                hint = "保存失败：\(error.localizedDescription)"
            }
            toast.show(hint ?? "")
        }
    }

    private func trimEnd(_ value: String) -> String {
        var end = value.endIndex
        while end > value.startIndex {
            let prev = value.index(before: end)
            if value[prev].isWhitespace {
                end = prev
            } else {
                break
            }
        }
        return String(value[..<end])
    }
}

private struct NovelParagraphFrameKey: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
