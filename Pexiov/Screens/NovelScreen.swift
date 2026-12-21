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
    @ObservedObject private var mutes = MuteStore.shared

    @State private var detail: Novel?
    @State private var error: String?
    @State private var hint: String?
    @State private var translating = false
    @State private var translateProgress = ""
    @State private var translateRatio: CGFloat = 0
    @State private var translationProgress: TranslationProgress?
    @State private var translationTask: Task<Void, Never>?
    @State private var showingTranslation = false
    @State private var scrollOffset: CGFloat = 0
    @State private var historySession: HistoryEntry?
    @State private var latestProgress: NovelProgress?
    @State private var progressSaveTask: Task<Void, Never>?
    @State private var restoredProgress = false
    @StateObject private var toast = ToastPresenter()

    private let repository = PixivRepository.shared

    private var shown: Novel { detail ?? novel }

    /// 当前小说命中的本机屏蔽（小说 / 画师 / 标签）。
    private var isMuted: Bool {
        mutes.hidden(id: shown.id, userId: shown.userId, tags: shown.tags, novel: true)
    }

    private var isScrolled: Bool {
        scrollOffset > 240
    }

    private var mutedEntries: [MuteEntry] {
        var list: [MuteEntry] = []
        if let entry = MuteEntry.novel(id: shown.id, title: shown.title), mutes.contains(entry) {
            list.append(entry)
        }
        if let entry = MuteEntry.user(id: shown.userId, name: shown.userName), mutes.contains(entry) {
            list.append(entry)
        }
        for tag in shown.tags {
            if let entry = MuteEntry.tag(name: tag), mutes.contains(entry) {
                list.append(entry)
            }
        }
        return list
    }

    private var paragraphs: [String] {
        guard let content = detail?.content else { return [] }
        return content.split(separator: "\n", omittingEmptySubsequences: false)
            .map { trimEnd(String($0)) }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private var progressCount: Int {
        paragraphs.count
    }

    private var canShowTranslation: Bool {
        showingTranslation && translationProgress?.lines.count == paragraphs.count
    }

    private var cacheKey: String {
        "\(novel.id)|\(ai.targetLang)|\(TranslationRules.cacheSuffix(ai.activeRules))|\(paragraphs.count)"
    }

    private var authorMeta: String {
        var meta = ""
        if !shown.charLabel.isEmpty { meta += "\(shown.charLabel) · " }
        if shown.readMinutes > 0 { meta += I18n.f("约 {0} 分钟 · ", String(describing: shown.readMinutes)) }
        meta += "PID \(shown.id)"
        return meta
    }

    private var aiButtonText: String {
        if translating { return I18n.t("取消翻译") }
        if let progress = translationProgress, progress.complete {
            return showingTranslation ? I18n.t("看原文") : I18n.t("看译文")
        }
        if let progress = translationProgress, progress.done > 0 || !progress.issues.isEmpty {
            return I18n.t("继续翻译")
        }
        return I18n.t("AI 翻译")
    }

    private var aiStatusText: String? {
        if translating {
            return translateProgress.isEmpty ? I18n.t("翻译中…") : translateProgress
        }
        if let progress = translationProgress, progress.lines.count == paragraphs.count {
            if progress.complete {
                return showingTranslation ? I18n.f("已完成 · {0}", String(describing: progressCount)) : I18n.t("原文")
            }
            if progress.done > 0 || !progress.issues.isEmpty {
                return I18n.f("已译 {0}/{1} · 待译 {2} 段", String(describing: progress.done), String(describing: progressCount), String(describing: progress.remaining))
            }
        }
        if !ai.isReady { return I18n.t("未配置") }
        return nil
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            if isMuted {
                mutedPlaceholder
            } else {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: 0)
                            .id("novel-top")
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ScrollOffsetReporter()

                        infoCard

                        if let sid = shown.seriesId, sid > 0 {
                            FlatTextButton(text: I18n.t("系列目录与追更"), fullWidth: true) {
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

                        ForEach(Array(paragraphs.enumerated()), id: \.offset) { index, paragraph in
                            let translatedLine: String? = {
                                guard canShowTranslation, let lines = translationProgress?.lines,
                                      lines.indices.contains(index) else { return nil }
                                return lines[index]
                            }()
                            if canShowTranslation, translatedLine == nil {
                                HStack(spacing: 8) {
                                    Text(I18n.f("第 {0} 段 · {1} · 原文", String(describing: index + 1), String(describing: translationProgress?.issues[index]?.label ?? I18n.t("待翻译"))))
                                        .font(.system(size: 11))
                                        .foregroundStyle(colors.onSurfaceVariant)
                                    if !translating {
                                        FlatTextButton(text: I18n.t("重试此段")) {
                                            translate(only: index)
                                        }
                                    }
                                }
                                .padding(.top, 2)
                            }
                            Text(translatedLine ?? paragraph)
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
                            if index == paragraphs.count - 1 {
                                Text(I18n.t("— 完 —"))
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
                    translationTask?.cancel()
                    if let latestProgress {
                        HistoryStore.shared.saveNovel(session: historySession, progress: latestProgress)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if detail != nil, isScrolled {
                        GlassIconButton(systemName: "chevron.up", label: I18n.t("回到开头")) {
                            withAnimation(.easeInOut(duration: 0.28)) {
                                proxy.scrollTo("novel-top", anchor: .top)
                            }
                        }
                        .padding(.trailing, 16)
                        .padding(.bottom, 16)
                        .transition(.opacity)
                    }
                }
            }
            }

            DetailTopBar(
                title: shown.title,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: isMuted ? nil : AnyView(topTrailing)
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
                    error = ErrorText.of(message: I18n.t("加载失败"))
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
        .task(id: cacheKey) {
            guard !paragraphs.isEmpty else { return }
            translationTask?.cancel()
            translating = false
            let count = paragraphs.count
            if let cached = AiTranslationCache.loadProgress(
                novelId: novel.id,
                lang: ai.targetLang,
                rules: ai.activeRules
            ), cached.lines.count == count {
                translationProgress = cached
                showingTranslation = true
            } else if let legacy = AiTranslationCache.load(
                novelId: novel.id,
                lang: ai.targetLang,
                rules: ai.activeRules
            ), legacy.count == count {
                translationProgress = TranslationProgress(lines: legacy.map { Optional($0) })
                showingTranslation = true
            } else {
                translationProgress = TranslationProgress(count: count)
                showingTranslation = false
            }
        }
    }

    // MARK: - 顶栏菜单 / 被屏蔽占位

    private var topTrailing: some View {
        HStack(spacing: 8) {
            Menu {
                Button {
                    if let entry = MuteEntry.novel(id: shown.id, title: shown.title) {
                        mute(entry)
                    }
                } label: {
                    Label(I18n.t("屏蔽此小说"), systemImage: "eye.slash")
                }
                if let entry = MuteEntry.user(id: shown.userId, name: shown.userName) {
                    Button {
                        mute(entry)
                    } label: {
                        Label(I18n.t("屏蔽画师"), systemImage: "person.crop.circle.badge.xmark")
                    }
                }
                if !shown.tags.isEmpty {
                    Divider()
                    ForEach(shown.tags, id: \.self) { tag in
                        Button {
                            if let entry = MuteEntry.tag(name: tag) {
                                mute(entry)
                            }
                        } label: {
                            Text(I18n.f("屏蔽标签 #{0}", String(describing: tag)))
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 40, height: 40)
                    .contentShape(Circle())
            }
            .pexiovGlass(Circle())
            .accessibilityLabel(I18n.t("屏蔽"))
            GlassIconButton(systemName: "arrow.down.to.line", label: I18n.t("保存为 txt")) {
                saveTxt()
            }
        }
    }

    private var mutedPlaceholder: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            Image(systemName: "eye.slash")
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(colors.onSurfaceVariant)
            Text(I18n.t("此小说已被屏蔽"))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(colors.onSurface)
            if !mutedEntries.isEmpty {
                NexioCard(cornerRadius: 20, padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(mutedEntries.enumerated()), id: \.element.key) { index, entry in
                            HStack(spacing: 10) {
                                Image(systemName: mutedIcon(entry.kind))
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                    .frame(width: 22)
                                Text(mutedLabel(entry))
                                    .font(.system(size: 13))
                                    .foregroundStyle(colors.onSurface)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                FlatTextButton(text: I18n.t("解除")) {
                                    Haptics.shared.impact(.light)
                                    withAnimation(.easeOut(duration: 0.18)) {
                                        mutes.setMuted(entry, false)
                                    }
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            if index < mutedEntries.count - 1 {
                                Rectangle()
                                    .fill(colors.dividerLine)
                                    .frame(height: 0.6)
                                    .padding(.horizontal, 14)
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
            }
            FlatTextButton(text: I18n.t("返回"), primary: true) {
                router.pop()
            }
            .padding(.top, 4)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func mutedIcon(_ kind: MuteKind) -> String {
        switch kind {
        case .work, .novel: return "eye.slash"
        case .user: return "person.crop.circle.badge.xmark"
        case .tag: return "number"
        }
    }

    private func mutedLabel(_ entry: MuteEntry) -> String {
        switch entry.kind {
        case .tag: return "#\(entry.label)"
        default: return entry.label
        }
    }

    private func mute(_ entry: MuteEntry) {
        Haptics.shared.impact(.light)
        mutes.setMuted(entry, true)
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
                        Text(I18n.f("系列：{0}", String(describing: series)) + (shown.seriesOrder.map { I18n.f(" · 第 {0} 话", String(describing: $0)) } ?? ""))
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
                    hint = I18n.t("已复制到剪贴板")
                    toast.show(I18n.t("已复制全文"))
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
                .accessibilityLabel(I18n.t("复制全文"))
            }
        }
    }

    @ViewBuilder
    private var aiCard: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            HStack(spacing: 8) {
                FlatTextButton(text: aiButtonText, primary: true) {
                    Haptics.shared.impact(.light)
                    if translating {
                        translationTask?.cancel()
                    } else if let progress = translationProgress, progress.complete {
                        withAnimation(.easeOut(duration: 0.2)) {
                            showingTranslation.toggle()
                        }
                    } else if !ai.isReady {
                        hint = I18n.t("先到 AI 翻译页里启用并配置当前引擎")
                        toast.show(I18n.t("先配置 AI 翻译"))
                        router.push(.aiSettings)
                    } else {
                        translate()
                    }
                }
                if !translating, translationProgress?.complete != true, !paragraphs.isEmpty {
                    FlatTextButton(text: I18n.t("切换引擎")) {
                        router.push(.aiSettings)
                    }
                }
                Spacer(minLength: 0)
                if let status = aiStatusText {
                    Text(status)
                        .font(.system(size: 10.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(2)
                        .multilineTextAlignment(.trailing)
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

    private func translate(only: Int? = nil) {
        guard !translating else { return }
        let source = paragraphs
        guard !source.isEmpty else { return }
        guard ai.isReady else {
            hint = I18n.t("先到 AI 翻译页里启用并配置当前引擎")
            toast.show(I18n.t("先配置 AI 翻译"))
            router.push(.aiSettings)
            return
        }
        let engine = ai.snapshot()
        let rules = ai.activeRules
        let language = ai.targetLang
        var current: TranslationProgress
        if let existing = translationProgress, existing.lines.count == source.count {
            current = existing
        } else if let cached = AiTranslationCache.loadProgress(novelId: novel.id, lang: language, rules: rules),
                  cached.lines.count == source.count {
            current = cached
        } else if let legacy = AiTranslationCache.load(novelId: novel.id, lang: language, rules: rules),
                  legacy.count == source.count {
            current = TranslationProgress(lines: legacy.map { Optional($0) })
        } else {
            current = TranslationProgress(count: source.count)
        }
        if current.complete {
            translationProgress = current
            showingTranslation = true
            return
        }
        translationProgress = current
        if only == nil {
            showingTranslation = true
        }
        translating = true
        translateProgress = I18n.f("翻译中 {0}/{1}", String(describing: current.done), String(describing: source.count))
        translateRatio = source.count > 0 ? CGFloat(current.done) / CGFloat(source.count) : 0
        let novelId = novel.id
        let task = Task { @MainActor in
            let outcome = await AiTranslator.shared.translateNovel(
                source: source,
                initial: current,
                only: only,
                engine: engine,
                rules: rules,
                language: language,
                onProgress: { done, total in
                    self.translateProgress = I18n.f("翻译中 {0}/{1}", String(describing: done), String(describing: total))
                    self.translateRatio = total > 0 ? CGFloat(done) / CGFloat(total) : 0
                },
                checkpoint: { snapshot in
                    self.translationProgress = snapshot
                    _ = AiTranslationCache.saveProgress(
                        novelId: novelId,
                        lang: language,
                        rules: rules,
                        progress: snapshot
                    )
                }
            )
            guard !Task.isCancelled else {
                self.translating = false
                self.translationTask = nil
                return
            }
            self.translationProgress = outcome.progress
            _ = AiTranslationCache.saveProgress(
                novelId: novelId,
                lang: language,
                rules: rules,
                progress: outcome.progress
            )
            self.translating = false
            self.translationTask = nil
            self.translateRatio = source.count > 0
                ? CGFloat(outcome.progress.done) / CGFloat(source.count)
                : 0
            if outcome.progress.complete {
                self.showingTranslation = true
                self.hint = I18n.t("已翻译并缓存")
            } else if let failure = outcome.failure {
                self.hint = I18n.f("翻译未完成：{0}", String(describing: failure.message))
                self.toast.show(I18n.f("翻译未完成：{0}", String(describing: failure.issue.label)))
            } else if outcome.progress.remaining > 0 {
                self.hint = I18n.f("还有 {0} 段待翻译", String(describing: outcome.progress.remaining))
            }
        }
        translationTask = task
    }

    private func saveTxt() {
        guard let content = detail?.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            hint = I18n.t("正文还没加载好")
            toast.show(I18n.t("正文还没加载好"))
            return
        }
        hint = I18n.t("保存中…")
        toast.show(I18n.t("开始保存…"))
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
            let result = await NovelSaver.saveText(
                fileName: "pixiv_novel_\(snapshot.id).txt",
                subDir: SettingsStore.shared.saveByType ? I18n.t("小说") : "",
                text: text
            )
            switch result {
            case .success:
                hint = I18n.t("已保存到 文件 App › Pexiov › NexioPixiv")
            case .failure(let error):
                hint = I18n.f("保存失败：{0}", String(describing: error.localizedDescription))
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
