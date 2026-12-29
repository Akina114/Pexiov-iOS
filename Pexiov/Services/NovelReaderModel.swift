import Foundation
import UIKit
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
    @Published private(set) var translationMode: NovelTranslationMode = .original
    @Published private(set) var translationProgress: TranslationProgress?
    @Published private(set) var translationRevision = 0
    @Published private(set) var translating = false
    @Published private(set) var translationStatus = ""
    @Published private(set) var session: HistoryEntry?
    @Published private(set) var embeddedImages: [String: NovelEmbeddedImage] = [:]
    @Published private(set) var imageAssets: [String: UIImage] = [:]
    @Published private(set) var imagesRevision = 0

    private var translationTask: Task<Void, Never>?
    private var hydrateTask: Task<Void, Never>?
    private var hydrateGeneration: UInt64 = 0
    private var restored = false
    private var style = ReaderStyle()
    private var contentSize = CGSize.zero
    private var appDark = false
    private let repository = PixivRepository.shared
    private let defaults = UserDefaults.standard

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
        if let raw = defaults.string(forKey: PrefsKeys.readerTranslationMode),
           let mode = NovelTranslationMode(rawValue: raw) {
            translationMode = mode
            showingTranslation = mode != .original
        }
    }

    func load() async {
        error = nil
        session = HistoryStore.shared.openNovel(novel)
        hydrateTask?.cancel()
        hydrateTask = nil
        hydrateGeneration &+= 1
        let hydrateToken = hydrateGeneration
        let loaded = await repository.novelDetail(id: novel.id)
        guard !Task.isCancelled else { return }
        if let loaded {
            detail = loaded
            embeddedImages = loaded.embeddedImages
            let parsed = NovelBlocks.build(loaded.content)
            blocks = parsed
            lines = NovelBlocks.paragraphLines(parsed)
            chapters = NovelBlocks.resolveChapters(parsed, prologueLabel: L10n.novelPrologue)
            loadCachedTranslation()
            if parsed.isEmpty {
                error = L10n.novelFailedToLoadTheText
            } else {
                hydrateTask = Task { @MainActor [weak self] in
                    guard let self else { return }
                    await self.hydrateEmbeddedImages()
                    if hydrateToken == self.hydrateGeneration {
                        self.hydrateTask = nil
                    }
                }
            }
        } else {
            error = L10n.novelFailedToLoadTheText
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
        let primaryLines: [String]
        var bilingualLines: [String]? = nil
        switch translationMode {
        case .original:
            primaryLines = lines
        case .translated:
            primaryLines = displayLines
        case .bilingual:
            primaryLines = lines
            if let progress = translationProgress, progress.lines.count == lines.count {
                bilingualLines = progress.lines.map { $0 ?? "" }
            }
        }
        layout = NovelTextLayout.build(
            blocks: blocks,
            lines: primaryLines,
            style: style,
            palette: palette,
            title: shown.title,
            author: shown.userName,
            size: size,
            paged: style.paged,
            images: imageAssets,
            bilingualLines: bilingualLines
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

    var currentParagraphIndex: Int? {
        if style.paged {
            return page(at: currentPage)?.paragraphIndex
        }
        let fallback = layout.pages.first(where: { $0.blockIndex == currentBlock })?.paragraphIndex
        return fallback ?? layout.scrollParagraphBlocks
            .filter { $0.value == currentBlock }
            .map(\.key)
            .min()
    }

    func excerpt(forParagraph paragraph: Int, limit: Int = 48) -> String {
        guard lines.indices.contains(paragraph) else { return "" }
        var text = lines[paragraph]
        if translationMode == .translated,
           let progress = translationProgress,
           progress.lines.indices.contains(paragraph),
           let translated = progress.lines[paragraph],
           !translated.isEmpty {
            text = translated
        }
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(cleaned.prefix(limit))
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
        let savedMode = defaults.string(forKey: PrefsKeys.readerTranslationMode)
            .flatMap(NovelTranslationMode.init(rawValue:))
        if let cached = AiTranslationCache.loadProgress(novelId: novel.id, lang: language, rules: rules),
           cached.lines.count == lines.count {
            translationProgress = cached
            translationRevision &+= 1
            let mode = savedMode ?? (cached.done > 0 ? .translated : .original)
            translationMode = mode
            showingTranslation = mode != .original
            return
        }
        if let legacy = AiTranslationCache.load(novelId: novel.id, lang: language, rules: rules),
           legacy.count == lines.count {
            let progress = TranslationProgress(lines: legacy.map { Optional($0) })
            translationProgress = progress
            translationRevision &+= 1
            let mode = savedMode ?? .translated
            translationMode = mode
            showingTranslation = mode != .original
            return
        }
        if let savedMode {
            translationMode = savedMode
            showingTranslation = savedMode != .original
        }
    }

    func setTranslationMode(_ mode: NovelTranslationMode) {
        translationMode = mode
        showingTranslation = mode != .original
        defaults.set(mode.rawValue, forKey: PrefsKeys.readerTranslationMode)
    }

    func toggleTranslation() {
        guard let progress = translationProgress, progress.done > 0 else {
            _ = startTranslation()
            return
        }
        setTranslationMode(translationMode == .translated ? .original : .translated)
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
            translationRevision &+= 1
            if translationMode == .original {
                setTranslationMode(.translated)
            } else {
                showingTranslation = true
            }
            return true
        }

        let engine = ai.snapshot()
        let rules = ai.activeRules
        let language = ai.targetLang
        let source = lines
        translationProgress = current
        translating = true
        translationStatus = L10n.novelTranslating(String(current.done), String(source.count))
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
                    self.translationStatus = L10n.novelTranslating(String(done), String(total))
                },
                checkpoint: { [weak self] snapshot in
                    guard let self else { return }
                    self.translationProgress = snapshot
                    self.translationRevision &+= 1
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
            self.translationRevision &+= 1
            _ = AiTranslationCache.saveProgress(
                novelId: novelId,
                lang: language,
                rules: rules,
                progress: outcome.progress
            )
            self.translating = false
            self.translationTask = nil
            if outcome.progress.complete {
                if self.translationMode == .original {
                    self.setTranslationMode(.translated)
                } else {
                    self.showingTranslation = true
                }
                self.translationStatus = L10n.novelTranslatedAndCached
            } else if let failure = outcome.failure {
                self.translationStatus = L10n.novelTranslationIncomplete(failure.message)
            } else {
                self.translationStatus = L10n.novelParagraphsLeftToTranslate(outcome.progress.remaining)
            }
        }
        return true
    }

    func cancelTranslation() {
        translationTask?.cancel()
        translationTask = nil
        translating = false
    }

    // MARK: - 内嵌插画

    func resolvedImage(for image: NovelImage) -> NovelEmbeddedImage? {
        embeddedImages[image.imageId]
            ?? image.pixivIllustId.flatMap { embeddedImages[$0] }
    }

    func orderedReaderImages() -> [NovelEmbeddedImage] {
        var out: [NovelEmbeddedImage] = []
        var seen = Set<String>()
        for block in blocks {
            guard case let .image(image) = block,
                  let resolved = resolvedImage(for: image),
                  seen.insert(resolved.id).inserted else { continue }
            out.append(resolved)
        }
        return out
    }

    private func hydrateEmbeddedImages() async {
        var resolved = embeddedImages
        var assets = imageAssets
        var changed = false
        for block in blocks {
            guard !Task.isCancelled else { return }
            guard case let .image(image) = block else { continue }
            let key = image.imageId
            var embedded = resolved[key] ?? image.pixivIllustId.flatMap { resolved[$0] }
            if embedded == nil,
               image.pixivPage == 1,
               let illustId = Int64(image.pixivIllustId ?? ""),
               let detail = await repository.illustDetail(id: illustId) {
                let url = detail.masterUrl.isEmpty ? detail.coverUrl : detail.masterUrl
                if !url.isEmpty {
                guard !Task.isCancelled else { return }
                let entry = NovelEmbeddedImage(
                    id: key,
                    displayUrl: url,
                    originalUrl: url,
                    width: detail.width,
                    height: detail.height
                )
                    resolved[key] = entry
                    embedded = entry
                    changed = true
                }
            }
            guard let embedded, !embedded.displayUrl.isEmpty else { continue }
            if assets[key] == nil {
                let loaded = await ImageLoader.shared.image(for: embedded.displayUrl, maxPixel: 1200)?.value
                guard !Task.isCancelled else { return }
                if let loaded {
                    assets[key] = loaded
                    changed = true
                }
            }
        }
        if !Task.isCancelled, changed {
            embeddedImages = resolved
            imageAssets = assets
            imagesRevision &+= 1
        }
    }
}
