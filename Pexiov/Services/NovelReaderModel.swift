import Foundation
import PexiovCore

/// 小说阅读器数据与排版状态（对应原版 `NovelViewModel` + 阅读器里的翻译/进度逻辑）。
@MainActor
final class NovelReaderModel: ObservableObject {
    let novel: Novel

    @Published private(set) var detail: Novel?
    @Published private(set) var error: String?
    @Published private(set) var blocks: [NovelBlock] = []
    @Published private(set) var lines: [String] = []
    @Published private(set) var chapters: [NovelChapterEntry] = []
    @Published private(set) var layout: NovelReaderLayout = .empty
    @Published var currentPage = 0
    @Published var currentBlock = 0
    @Published private(set) var showingTranslation = false
    @Published private(set) var translationProgress: TranslationProgress?
    @Published private(set) var translating = false
    @Published private(set) var translationStatus = ""
    @Published private(set) var session: HistoryEntry?

    private var translationTask: Task<Void, Never>?
    private var restored = false
    private var style = ReaderStyle()
    private var contentSize = CGSize.zero
    private var appDark = false
    private let repository = PixivRepository.shared

    var shown: Novel { detail ?? novel }

    var displayLines: [String] {
        guard showingTranslation, let progress = translationProgress,
              progress.lines.count == lines.count else { return lines }
        return lines.enumerated().map { index, original in
            progress.lines[index] ?? original
        }
    }

    init(novel: Novel) {
        self.novel = novel
    }

    func load() async {
        error = nil
        session = HistoryStore.shared.openNovel(novel)
        let loaded = await repository.novelDetail(id: novel.id)
        if let loaded {
            detail = loaded
            let parsed = NovelBlocks.build(loaded.content)
            blocks = parsed
            lines = NovelBlocks.paragraphLines(parsed)
            chapters = NovelBlocks.resolveChapters(parsed, prologueLabel: I18n.t("序章"))
            loadCachedTranslation()
            if parsed.isEmpty {
                error = I18n.t("正文加载失败")
            }
        } else {
            error = I18n.t("正文加载失败")
        }
    }

    func rebuild(style: ReaderStyle, size: CGSize, appDark: Bool) {
        self.style = style
        self.contentSize = size
        self.appDark = appDark
        guard !blocks.isEmpty, size.width > 1, size.height > 1 else {
            layout = .empty
            return
        }
        let palette = NovelReaderPalette.resolve(paper: style.paper, appDark: appDark)
        let anchor = page(at: currentPage)?.paragraphIndex
        layout = NovelTextLayout.build(
            blocks: blocks,
            lines: displayLines,
            style: style,
            palette: palette,
            title: shown.title,
            author: shown.userName,
            size: size,
            paged: style.paged
        )
        if let anchor, let mapped = pageForParagraph(anchor) {
            currentPage = mapped
        } else if currentPage >= layout.pages.count {
            currentPage = max(0, layout.pages.count - 1)
        }
        if style.paged, let page = page(at: currentPage), page.blockIndex != currentBlock {
            currentBlock = page.blockIndex
        }
    }

    /// 首次进入恢复断点：返回应显示的页（分页模式）。
    func restorePage() -> Int? {
        guard !restored else { return nil }
        restored = true
        guard let saved = session?.progress,
              let paragraph = saved.resolve(lines: lines) else { return nil }
        if style.paged {
            let candidates = layout.pages.filter { $0.paragraphIndex == paragraph }
            let length = Double(candidates.first?.paragraphLength ?? 1)
            let target = Double(saved.offset) / Double(max(saved.height, 1)) * length
            let page = candidates.last(where: { Double($0.paragraphOffset) <= target })?.id
                ?? candidates.first?.id
                ?? layout.paragraphPages[paragraph]
                ?? layout.pages.first(where: { ($0.paragraphIndex ?? Int.max) >= paragraph })?.id
                ?? 0
            currentPage = page
            currentBlock = self.page(at: page)?.blockIndex ?? 0
            return page
        }
        if let block = blockIndex(forParagraph: paragraph) {
            currentBlock = block
        }
        return paragraph
    }

    func blockIndex(forParagraph paragraph: Int) -> Int? {
        if let block = layout.scrollParagraphBlocks[paragraph] {
            return block
        }
        if let id = layout.paragraphPages[paragraph], let page = page(at: id) {
            return page.blockIndex
        }
        return layout.pages.first(where: { $0.paragraphIndex == paragraph })?.blockIndex
    }

    func pageForChapter(blockIndex: Int) -> Int? {
        layout.chapterPages[blockIndex]
            ?? layout.pages.first(where: { $0.blockIndex >= blockIndex })?.id
    }

    func pageForParagraph(_ paragraph: Int) -> Int? {
        layout.paragraphPages[paragraph]
            ?? layout.pages.first(where: { ($0.paragraphIndex ?? Int.max) >= paragraph })?.id
    }

    func selectPage(_ page: Int) {
        guard !layout.pages.isEmpty else { return }
        let clamped = min(max(page, 0), layout.pages.count - 1)
        if currentPage != clamped {
            currentPage = clamped
        }
        if let info = self.page(at: clamped), info.blockIndex != currentBlock {
            currentBlock = info.blockIndex
        }
    }

    func saveProgress() {
        guard !lines.isEmpty else { return }
        let page = self.page(at: currentPage)
            ?? layout.pages.first(where: { $0.id >= currentPage && $0.paragraphIndex != nil })
        guard let page else { return }
        saveProgress(
            paragraph: page.paragraphIndex ?? 0,
            offset: page.paragraphOffset,
            height: max(page.paragraphLength, 1)
        )
    }

    private func page(at id: Int) -> NovelPage? {
        guard id >= 0, id < layout.pages.count, layout.pages[id].id == id else { return nil }
        return layout.pages[id]
    }

    func saveProgress(paragraph: Int) {
        let height = max(layout.scrollParagraphRanges[paragraph]?.length ?? 1, 1)
        saveProgress(paragraph: paragraph, offset: 0, height: height)
    }

    private func saveProgress(paragraph: Int, offset: Int, height: Int) {
        guard let session, lines.indices.contains(paragraph),
              let progress = NovelProgress.capture(lines: lines, index: paragraph, offset: offset, height: height) else {
            return
        }
        HistoryStore.shared.saveNovel(session: session, progress: progress)
    }

    func paragraph(at location: Int, in scrollLayout: NovelReaderLayout) -> Int? {
        let ordered = scrollLayout.scrollParagraphOrder
        guard let first = ordered.first else { return nil }
        var lower = 0
        var upper = ordered.count
        while lower < upper {
            let mid = (lower + upper) / 2
            if ordered[mid].location <= location {
                lower = mid + 1
            } else {
                upper = mid
            }
        }
        let index = lower - 1
        return index >= 0 ? ordered[index].paragraph : first.paragraph
    }

    // MARK: - 翻译

    func loadCachedTranslation() {
        let language = AiSettings.shared.targetLang
        let rules = AiSettings.shared.activeRules
        if let cached = AiTranslationCache.loadProgress(novelId: novel.id, lang: language, rules: rules),
           cached.lines.count == lines.count {
            translationProgress = cached
            showingTranslation = cached.done > 0
            return
        }
        if let legacy = AiTranslationCache.load(novelId: novel.id, lang: language, rules: rules),
           legacy.count == lines.count {
            let progress = TranslationProgress(lines: legacy.map { Optional($0) })
            translationProgress = progress
            showingTranslation = true
        }
    }

    func toggleTranslation() {
        guard let progress = translationProgress, progress.done > 0 else {
            _ = startTranslation()
            return
        }
        showingTranslation.toggle()
    }

    @discardableResult
    func startTranslation() -> Bool {
        guard !translating else { return true }
        guard !lines.isEmpty else { return true }
        let ai = AiSettings.shared
        guard ai.isReady else { return false }

        var current: TranslationProgress
        if let existing = translationProgress, existing.lines.count == lines.count {
            current = existing
        } else {
            current = TranslationProgress(count: lines.count)
        }
        if current.complete {
            translationProgress = current
            showingTranslation = true
            return true
        }

        let engine = ai.snapshot()
        let rules = ai.activeRules
        let language = ai.targetLang
        let source = lines
        translationProgress = current
        translating = true
        translationStatus = I18n.f("翻译中 {0}/{1}", String(current.done), String(source.count))
        let novelId = novel.id
        translationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let outcome = await AiTranslator.shared.translateNovel(
                source: source,
                initial: current,
                engine: engine,
                rules: rules,
                language: language,
                onProgress: { [weak self] done, total in
                    guard let self else { return }
                    self.translationStatus = I18n.f("翻译中 {0}/{1}", String(done), String(total))
                },
                checkpoint: { [weak self] snapshot in
                    guard let self else { return }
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
            if outcome.progress.complete {
                self.showingTranslation = true
                self.translationStatus = I18n.t("已翻译并缓存")
            } else if let failure = outcome.failure {
                self.translationStatus = I18n.f("翻译未完成：{0}", failure.message)
            } else {
                self.translationStatus = I18n.f("还有 {0} 段待翻译", String(outcome.progress.remaining))
            }
        }
        return true
    }

    func cancelTranslation() {
        translationTask?.cancel()
        translationTask = nil
        translating = false
    }
}
