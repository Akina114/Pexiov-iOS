import SwiftUI
import UIKit
import PexiovCore

/// 沉浸式小说阅读器（对应原版 `NovelReaderScreen.kt`）：
/// 分页 / 滚动、目录、排版纸面、注音着重、插图占位、内链外链、AI 翻译与断点续读。
@MainActor
struct NovelReaderScreen: View {
    let novel: Novel

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @ObservedObject private var settings = NovelReaderSettings.shared
    @ObservedObject private var bookmarks = NovelBookmarksStore.shared
    @StateObject private var model: NovelReaderModel

    @State private var chrome = true
    @State private var sliderValue: Double = 0
    @State private var draggingSlider = false
    @State private var scrollTarget: Int?
    @State private var scrollToken = 0
    @State private var lastScrollParagraph = -1
    @State private var scrollAtTop = true
    @State private var lastBuildSize = CGSize.zero
    @State private var didRestoreScroll = false
    @State private var lastBuiltStyle: ReaderStyle?
    @State private var lastBuiltTranslationMode: NovelTranslationMode?
    @State private var lastBuiltTranslationRevision = -1
    @State private var lastBuiltImagesRevision = -1
    @State private var lastBuiltPaged: Bool?
    @State private var hideChromeTask: Task<Void, Never>?
    @State private var scrollSaveTask: Task<Void, Never>?
    @State private var pendingSaveParagraph: Int?

    init(novel: Novel) {
        self.novel = novel
        _model = StateObject(wrappedValue: NovelReaderModel(novel: novel))
        #if DEBUG
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "pexiovReaderScroll") || defaults.bool(forKey: "pexiovReaderDark") || defaults.bool(forKey: "pexiovReaderPaged") {
            var style = NovelReaderSettings.shared.style
            if defaults.bool(forKey: "pexiovReaderScroll") { style.paged = false }
            if defaults.bool(forKey: "pexiovReaderPaged") { style.paged = true }
            if defaults.bool(forKey: "pexiovReaderDark") { style.paper = .dark }
            NovelReaderSettings.shared.set(style)
        }
        #endif
    }

    private var palette: NovelReaderPalette {
        NovelReaderPalette.resolve(paper: settings.style.paper, appDark: isAppDark)
    }

    private var isAppDark: Bool {
        colorScheme == .dark
    }

    private var effectiveDark: Bool {
        palette.isDark
    }

    private var progressFraction: Double {
        if settings.style.paged {
            guard model.layout.pages.count > 1 else { return 0 }
            return Double(model.currentPage) / Double(model.layout.pages.count - 1)
        }
        guard model.lines.count > 1 else { return 0 }
        let paragraph = min(max(lastScrollParagraph, 0), model.lines.count - 1)
        return Double(paragraph) / Double(model.lines.count - 1)
    }

    private var shownFraction: Double {
        draggingSlider ? sliderValue : progressFraction
    }

    var body: some View {
        GeometryReader { geo in
            let horizontal = CGFloat(settings.style.horizontalMargin) + metrics.leadingInset
            let rightHorizontal = CGFloat(settings.style.horizontalMargin)
            let vertical = CGFloat(settings.style.verticalMargin)
            let fullHeight = max(geo.size.height, metrics.height)
            let contentWidth = max(1, geo.size.width - horizontal - rightHorizontal)
            let contentHeight = max(
                1,
                fullHeight - metrics.safeTop - metrics.safeBottom - ReaderChrome.top - ReaderChrome.bottom - vertical * 2
            )
            let contentSize = CGSize(width: contentWidth, height: contentHeight)
            let scrollInsets = UIEdgeInsets(
                top: metrics.safeTop + ReaderChrome.top + vertical,
                left: horizontal,
                bottom: metrics.safeBottom + ReaderChrome.bottom + vertical,
                right: rightHorizontal
            )

            ZStack(alignment: .top) {
                palette.swiftBackground.ignoresSafeArea()

                if model.blocks.isEmpty {
                    emptyState
                } else if settings.style.paged {
                    pagedContent(
                        size: contentSize,
                        fullSize: CGSize(width: geo.size.width, height: fullHeight),
                        horizontal: horizontal,
                        vertical: vertical
                    )
                } else {
                    scrollContent(insets: scrollInsets)
                }

                if !model.blocks.isEmpty {
                    bottomChrome
                        .padding(.horizontal, 20)
                        .padding(.bottom, metrics.safeBottom + 32)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .offset(y: chrome ? 0 : metrics.safeBottom + ReaderChrome.bottom + 60)
                        .opacity(chrome ? 1 : 0)
                        .allowsHitTesting(chrome)
                        .accessibilityHidden(!chrome)
                        .environment(\.colorScheme, palette.isDark ? .dark : .light)
                    topChrome
                        .offset(y: chrome ? 0 : -(metrics.safeTop + ReaderChrome.top + 8))
                        .opacity(chrome ? 1 : 0)
                        .allowsHitTesting(chrome)
                        .accessibilityHidden(!chrome)
                        .environment(\.colorScheme, palette.isDark ? .dark : .light)
                }

                if model.translating {
                    translationBadge
                        .environment(\.colorScheme, palette.isDark ? .dark : .light)
                }
            }
            .ignoresSafeArea()
            .frame(width: geo.size.width, height: fullHeight, alignment: .top)
            .offset(y: max(0, (fullHeight - geo.size.height) / 2))
            .statusBarHidden(true)
            .onAppear {
                rebuildIfNeeded(size: contentSize)
                UIApplication.shared.isIdleTimerDisabled = settings.style.keepScreenOn
            }
            .onChange(of: settings.style) { _, _ in
                rebuildIfNeeded(size: contentSize)
            }
            .onChange(of: contentSize) { _, _ in
                rebuildIfNeeded(size: contentSize)
            }
            .onChange(of: model.blocks) { _, _ in
                rebuildIfNeeded(size: contentSize)
            }
            .onChange(of: model.translationMode) { _, _ in
                rebuildIfNeeded(size: contentSize)
            }
            .onChange(of: model.translationRevision) { _, _ in
                rebuildIfNeeded(size: contentSize)
            }
            .onChange(of: model.imagesRevision) { _, _ in
                rebuildIfNeeded(size: contentSize)
            }
            .onChange(of: model.layout.pages.count) { _, _ in
                restoreIfNeeded()
            }
            .onChange(of: settings.style.keepScreenOn) { _, value in
                UIApplication.shared.isIdleTimerDisabled = value
            }
            .onChange(of: model.currentPage) { _, page in
                if settings.style.paged {
                    model.selectPage(page)
                    schedulePageProgressSave()
                }
                sliderValue = progressFraction
                if isAtTop {
                    revealChromeAtTop()
                } else if settings.style.paged {
                    hideChromeImmediately()
                } else {
                    scheduleAutoHide(after: 1.4)
                }
            }
            .onChange(of: model.translating) { _, translating in
                if translating {
                    hideChromeTask?.cancel()
                } else if chrome {
                    scheduleAutoHide(after: 4.0)
                }
            }
            .onChange(of: draggingSlider) { _, dragging in
                if dragging {
                    hideChromeTask?.cancel()
                } else if chrome {
                    scheduleAutoHide(after: 3.0)
                }
            }
            .onDisappear {
                hideChromeTask?.cancel()
                scrollSaveTask?.cancel()
                scrollSaveTask = nil
                UIApplication.shared.isIdleTimerDisabled = false
                if settings.style.paged {
                    model.saveProgress()
                } else {
                    let paragraph = pendingSaveParagraph ?? (lastScrollParagraph >= 0 ? lastScrollParagraph : nil)
                    pendingSaveParagraph = nil
                    if let paragraph {
                        model.saveProgress(paragraph: paragraph)
                    }
                }
                model.cancelTranslation()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    flushPendingProgress()
                }
            }
            .task {
                await model.load()
                sliderValue = progressFraction
            }
        }
        .ignoresSafeArea()
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            if let error = model.error {
                Text(error)
                    .font(.system(size: 15))
                    .foregroundStyle(palette.swiftSubtle)
                FlatTextButton(text: L10n.commonRetry, primary: true) {
                    Task { await model.load() }
                }
            } else {
                ProgressView()
                Text(L10n.novelLoadingText)
                    .font(.system(size: 13))
                    .foregroundStyle(palette.swiftSubtle)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 分页

    @ViewBuilder
    private func pagedContent(size: CGSize, fullSize: CGSize, horizontal: CGFloat, vertical: CGFloat) -> some View {
        TabView(selection: $model.currentPage) {
            ForEach(model.layout.pages) { page in
                Color.clear
                    .frame(width: size.width, height: size.height)
                    .overlay {
                        if abs(page.id - model.currentPage) <= 1 {
                            NovelTextPageView(
                                attributed: page.text,
                                scrollable: false,
                                insets: .zero,
                                palette: palette,
                                onTap: { fraction in handleTap(fraction: fraction) },
                                onLink: handleLink
                            )
                        } else {
                            palette.swiftBackground
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, horizontal)
                    .padding(.top, metrics.safeTop + ReaderChrome.top + vertical)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .tag(page.id)
            }
        }
        .frame(width: fullSize.width, height: fullSize.height)
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea()
        .background(palette.swiftBackground)
    }

    // MARK: - 滚动

    @ViewBuilder
    private func scrollContent(insets: UIEdgeInsets) -> some View {
        NovelTextPageView(
            attributed: model.layout.scrollText,
            scrollable: true,
            insets: insets,
            palette: palette,
            onTap: { fraction in handleTap(fraction: fraction) },
            onLink: handleLink,
            onScrollCharacter: { location in
                guard didRestoreScroll else { return }
                guard let paragraph = model.paragraph(at: location, in: model.layout) else { return }
                guard paragraph != lastScrollParagraph else { return }
                lastScrollParagraph = paragraph
                if let block = model.blockIndex(forParagraph: paragraph), block != model.currentBlock {
                    model.currentBlock = block
                }
                scheduleProgressSave(paragraph)
                let nextSlider = model.lines.isEmpty ? 0 : Double(paragraph) / Double(max(model.lines.count - 1, 1))
                if abs(sliderValue - nextSlider) > 0.0001 {
                    sliderValue = nextSlider
                }
            },
            onUserScroll: {
                scrollAtTop = false
                hideChromeTask?.cancel()
                if chrome {
                    withAnimation(chromeHideAnimation) { chrome = false }
                }
            },
            onScrollAtTop: { top in
                guard scrollAtTop != top else { return }
                scrollAtTop = top
                if top {
                    revealChromeAtTop()
                }
            },
            jumpLocation: scrollTarget,
            jumpToken: scrollToken
        )
        .ignoresSafeArea()
        .background(palette.swiftBackground)
    }

    // MARK: - Chrome

    private var topChrome: some View {
        HStack(spacing: 8) {
            readerButton("chevron.left", label: L10n.commonBack) { router.pop() }
            Text(model.shown.title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.swiftInk)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .frame(maxWidth: .infinity)
                .liquidGlass(Capsule(style: .continuous))
            moreMenu
        }
        .padding(.horizontal, 10)
        .padding(.top, metrics.safeTop + 4)
    }

    private var bottomChrome: some View {
        VStack(spacing: 6) {
            if model.translating {
                Text(model.translationStatus)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.swiftInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .liquidGlass(Capsule())
            }
            Text("\(Int((shownFraction * 100).rounded()))%")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.swiftInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .liquidGlass(Capsule())
            HStack(spacing: 8) {
                readerButton("chevron.left", label: L10n.novelPreviousPage, compact: true) {
                    turnPage(by: -1)
                }
                Slider(
                    value: Binding(
                        get: { shownFraction },
                        set: { value in
                            draggingSlider = true
                            sliderValue = value
                        }
                    ),
                    in: 0...1,
                    onEditingChanged: { editing in
                        if !editing {
                            seek(to: sliderValue)
                            draggingSlider = false
                        }
                    }
                )
                .frame(maxWidth: .infinity)
                .tint(palette.swiftInk)
                readerButton("chevron.right", label: L10n.novelNextPage, compact: true) {
                    turnPage(by: 1)
                }
            }
            HStack(spacing: 12) {
                tocMenu
                pageModeMenu
                bookmarkMenu
                translationMenu
                themeMenu
                readerMenu("gearshape", label: L10n.novelReaderSettings) {
                    readerSettingsMenu
                }
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .liquidGlass(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: Color.black.opacity(0.16), radius: 16, x: 0, y: 8)
    }

    private var translationBadge: some View {
        VStack {
            Spacer()
            HStack(spacing: 6) {
                ProgressView()
                    .tint(palette.swiftInk)
                Text(model.translationStatus.isEmpty ? L10n.commonTranslating : model.translationStatus)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.swiftInk)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .liquidGlass(Capsule())
            .padding(.bottom, metrics.safeBottom + ReaderChrome.bottom + 12)
        }
        .allowsHitTesting(false)
    }

    private var currentChapterIndex: Int? {
        guard !model.chapters.isEmpty else { return nil }
        return model.chapters.lastIndex(where: { $0.blockIndex <= model.currentBlock })
    }

    private func chapterTitle(_ chapter: NovelChapterEntry, index: Int) -> String {
        let prefix = chapter.isPrologue ? L10n.novelPrologue : "\(index + 1)"
        return "\(prefix). \(chapter.title)"
    }

    private func readerMenu<MenuContent: View>(
        _ systemName: String,
        label: String,
        @ViewBuilder content: () -> MenuContent
    ) -> some View {
        Menu {
            content()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(palette.swiftInk)
                .frame(width: 40, height: 40)
                .contentShape(Circle())
                .liquidGlass(Circle(), interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var tocMenu: some View {
        readerMenu("list.bullet", label: L10n.novelContents) {
            if model.chapters.isEmpty {
                Button(L10n.novelThisNovelHasNoChapters) {}
                    .disabled(true)
            } else {
                ForEach(Array(model.chapters.enumerated()), id: \.offset) { index, chapter in
                    Button {
                        Haptics.shared.impact(.light)
                        jump(toBlock: chapter.blockIndex, paged: settings.style.paged)
                    } label: {
                        if currentChapterIndex == index {
                            Label(chapterTitle(chapter, index: index), systemImage: "checkmark")
                        } else {
                            Text(chapterTitle(chapter, index: index))
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var pageModeOptions: some View {
        Button {
            settings.update { $0.paged = true }
        } label: {
            Label(L10n.novelHorizontalPaging, systemImage: settings.style.paged ? "checkmark" : "arrow.left.and.right")
        }
        Button {
            settings.update { $0.paged = false }
        } label: {
            Label(L10n.novelVerticalScroll, systemImage: settings.style.paged ? "arrow.up.and.down" : "checkmark")
        }
    }

    private var pageModeMenu: some View {
        readerMenu(
            settings.style.paged ? "arrow.left.and.right" : "arrow.up.and.down",
            label: L10n.novelPageMode
        ) {
            pageModeOptions
        }
    }

    @ViewBuilder
    private var paperOptions: some View {
        ForEach(ReaderPaper.allCases, id: \.self) { paper in
            Button {
                Haptics.shared.impact(.light)
                settings.update { $0.paper = paper }
            } label: {
                let selected = settings.style.paper == paper
                let icon = selected
                    ? "checkmark"
                    : (NovelReaderPalette.resolve(paper: paper, appDark: isAppDark).isDark ? "moon.fill" : "sun.max.fill")
                Label(paper.label, systemImage: icon)
            }
        }
    }

    private var themeMenu: some View {
        readerMenu(effectiveDark ? "sun.max.fill" : "moon.fill", label: L10n.novelPaper2) {
            paperOptions
        }
    }

    /// 阅读设置：一级分类 → 二级子菜单 → 三级取值，沿用工具栏其它菜单的原生弹出效果。
    @ViewBuilder
    private var readerSettingsMenu: some View {
        Menu {
            pageModeOptions
        } label: {
            Label(L10n.novelPageMode, systemImage: settings.style.paged ? "arrow.left.and.right" : "arrow.up.and.down")
        }

        Menu {
            fontSizeMenu
            lineSpacingMenu
            paragraphSpacingMenu
            fontMenu
            weightMenu
        } label: {
            Label(L10n.novelTypography, systemImage: "textformat")
        }

        Menu {
            paperOptions
        } label: {
            Label(L10n.novelPaper2, systemImage: effectiveDark ? "sun.max.fill" : "moon.fill")
        }

        Menu {
            marginSubmenu(
                title: L10n.novelHorizontalMargins,
                value: settings.style.horizontalMargin,
                range: ReaderStyle.minHorizontalMargin...ReaderStyle.maxHorizontalMargin
            ) { value in
                updateStyle { $0.horizontalMargin = value }
            }
            marginSubmenu(
                title: L10n.novelVerticalMargins,
                value: settings.style.verticalMargin,
                range: ReaderStyle.minVerticalMargin...ReaderStyle.maxVerticalMargin
            ) { value in
                updateStyle { $0.verticalMargin = value }
            }
        } label: {
            Label(L10n.novelMargins, systemImage: "rectangle.dashed")
        }

        Menu {
            toggleItem(L10n.novelFirstLineIndent, isOn: settings.style.indent) {
                updateStyle { $0.indent.toggle() }
            }
            toggleItem(L10n.novelRubyEmphasisMarks, isOn: settings.style.showRuby) {
                updateStyle { $0.showRuby.toggle() }
            }
            toggleItem(L10n.novelKeepScreenOn, isOn: settings.style.keepScreenOn) {
                updateStyle { $0.keepScreenOn.toggle() }
            }
        } label: {
            Label(L10n.novelDisplay, systemImage: "eye")
        }

        Divider()

        Button(role: .destructive) {
            Haptics.shared.impact(.light)
            settings.reset()
        } label: {
            Label(L10n.novelReset, systemImage: "arrow.counterclockwise")
        }
    }

    private var fontSizeMenu: some View {
        Menu {
            ForEach(ReaderStyle.minFont...ReaderStyle.maxFont, id: \.self) { size in
                Button {
                    updateStyle { $0.fontSize = size }
                } label: {
                    checkLabel("\(size)", selected: settings.style.fontSize == size)
                }
            }
        } label: {
            Label("\(L10n.novelFontSize) · \(settings.style.fontSize)", systemImage: "textformat.size")
        }
    }

    private var lineSpacingMenu: some View {
        let labels = [L10n.novelTight, L10n.novelStandard, L10n.novelLoose]
        let current = nearestIndex(ReaderStyle.lineSpacings, target: settings.style.lineSpacing)
        return Menu {
            ForEach(Array(ReaderStyle.lineSpacings.enumerated()), id: \.offset) { index, value in
                Button {
                    updateStyle { $0.lineSpacing = value }
                } label: {
                    checkLabel(labels[index], selected: settings.style.lineSpacing == value)
                }
            }
        } label: {
            Label("\(L10n.novelLineSpacing) · \(labels[current])", systemImage: "line.3.horizontal")
        }
    }

    private var paragraphSpacingMenu: some View {
        let labels = [L10n.novelSmall, L10n.novelMedium, L10n.novelLarge]
        let current = nearestIndex(ReaderStyle.paragraphSpacings, target: settings.style.paragraphSpacing)
        return Menu {
            ForEach(Array(ReaderStyle.paragraphSpacings.enumerated()), id: \.offset) { index, value in
                Button {
                    updateStyle { $0.paragraphSpacing = value }
                } label: {
                    checkLabel(labels[index], selected: settings.style.paragraphSpacing == value)
                }
            }
        } label: {
            Label("\(L10n.novelParagraphSpacing) · \(labels[current])", systemImage: "text.alignleft")
        }
    }

    private var fontMenu: some View {
        Menu {
            ForEach(ReaderFont.allCases, id: \.self) { font in
                Button {
                    updateStyle { $0.font = font }
                } label: {
                    checkLabel(font.label, selected: settings.style.font == font)
                }
            }
        } label: {
            Label("\(L10n.novelFont) · \(settings.style.font.label)", systemImage: "character")
        }
    }

    private var weightMenu: some View {
        let labels = [L10n.novelLight, L10n.novelRegular, L10n.novelSemibold, L10n.novelBold]
        let current = nearestIndex(ReaderStyle.weights, target: settings.style.weight)
        return Menu {
            ForEach(Array(ReaderStyle.weights.enumerated()), id: \.offset) { index, value in
                Button {
                    updateStyle { $0.weight = value }
                } label: {
                    checkLabel(labels[index], selected: settings.style.weight == value)
                }
            }
        } label: {
            Label("\(L10n.novelWeight) · \(labels[current])", systemImage: "bold")
        }
    }

    private func marginSubmenu(
        title: String,
        value: Int,
        range: ClosedRange<Int>,
        onPick: @escaping (Int) -> Void
    ) -> some View {
        Menu {
            ForEach(range, id: \.self) { option in
                Button {
                    onPick(option)
                } label: {
                    checkLabel("\(option)", selected: value == option)
                }
            }
        } label: {
            Text("\(title) · \(value)")
        }
    }

    private func toggleItem(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            checkLabel(title, selected: isOn)
        }
    }

    @ViewBuilder
    private func checkLabel(_ title: String, selected: Bool) -> some View {
        if selected {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    private func updateStyle(_ transform: (inout ReaderStyle) -> Void) {
        Haptics.shared.impact(.light)
        settings.update(transform)
    }

    private func nearestIndex(_ values: [Double], target: Double) -> Int {
        values.indices.min(by: { abs(values[$0] - target) < abs(values[$1] - target) }) ?? 0
    }

    private func nearestIndex(_ values: [Int], target: Int) -> Int {
        values.indices.min(by: { abs(values[$0] - target) < abs(values[$1] - target) }) ?? 0
    }

    private func readerButton(
        _ systemName: String,
        label: String,
        compact: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: compact ? 16 : 18, weight: .semibold))
                .foregroundStyle(palette.swiftInk)
                .frame(width: compact ? 34 : 40, height: compact ? 34 : 40)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .liquidGlass(Circle(), interactive: true)
        .accessibilityLabel(label)
    }

    // MARK: - 交互

    private var bookmarkMenu: some View {
        let list = bookmarks.list(for: novel.id)
        let hasCurrent = list.contains { $0.blockIndex == model.currentBlock }
        return readerMenu(hasCurrent ? "bookmark.fill" : "bookmark", label: L10n.novelBookmarks2) {
            Button(hasCurrent ? L10n.novelRemoveBookmarkOnThisPage : L10n.novelAddBookmarkOnThisPage) {
                toggleBookmark(list)
            }
            if !list.isEmpty {
                Divider()
                ForEach(list.prefix(20)) { bookmark in
                    Button {
                        jump(toBookmark: bookmark)
                    } label: {
                        Text(bookmarkLabel(bookmark))
                    }
                }
                Menu(L10n.novelDeleteBookmarks) {
                    ForEach(list) { bookmark in
                        Button(L10n.novelDelete(String(bookmark.excerpt.prefix(24)))) {
                            bookmarks.remove(id: bookmark.id)
                        }
                    }
                }
            }
        }
    }

    private func bookmarkLabel(_ bookmark: NovelBookmark) -> String {
        let prefix = bookmark.chapterTitle.isEmpty
            ? String(bookmark.excerpt.prefix(18))
            : bookmark.chapterTitle
        let excerpt = bookmark.chapterTitle.isEmpty ? "" : " · \(bookmark.excerpt.prefix(18))"
        return "\(prefix)\(excerpt)"
    }

    private func toggleBookmark(_ list: [NovelBookmark]) {
        if let existing = list.first(where: { $0.blockIndex == model.currentBlock }) {
            bookmarks.remove(id: existing.id)
            Haptics.shared.impact(.light)
            return
        }
        let paragraph: Int?
        if settings.style.paged {
            paragraph = model.currentParagraphIndex ?? (lastScrollParagraph >= 0 ? lastScrollParagraph : nil)
        } else {
            paragraph = lastScrollParagraph >= 0 ? lastScrollParagraph : model.currentParagraphIndex
        }
        let paragraphIndex = paragraph ?? 0
        let excerpt = model.excerpt(forParagraph: paragraphIndex)
        let chapter = model.chapters.last(where: { $0.blockIndex <= model.currentBlock })?.title ?? ""
        bookmarks.add(
            novelId: novel.id,
            blockIndex: model.currentBlock,
            paragraphIndex: paragraphIndex,
            chapterTitle: chapter,
            excerpt: excerpt.isEmpty
                ? L10n.novelSection(String(describing: model.currentBlock + 1))
                : excerpt
        )
        Haptics.shared.impact(.light)
    }

    private func jump(toBookmark bookmark: NovelBookmark) {
        if bookmark.paragraphIndex >= 0, bookmark.paragraphIndex < model.lines.count {
            jump(toParagraph: bookmark.paragraphIndex)
        } else {
            jump(toBlock: bookmark.blockIndex, paged: settings.style.paged)
        }
    }

    private var translationMenu: some View {
        let icon = model.showingTranslation || model.translating
            ? "character.bubble.fill"
            : "character.bubble"
        return readerMenu(icon, label: L10n.commonTranslate) {
            if model.translating {
                Button {
                    model.cancelTranslation()
                } label: {
                    Label(L10n.commonCancelTranslation, systemImage: "xmark")
                }
            } else {
                Button {
                    if !model.startTranslation() {
                        router.push(.aiSettings)
                    }
                } label: {
                    Label(L10n.commonAiTranslate, systemImage: "sparkles")
                }
            }
            if let progress = model.translationProgress, progress.done > 0 || progress.complete {
                Divider()
                ForEach(NovelTranslationMode.allCases, id: \.self) { mode in
                    Button {
                        model.setTranslationMode(mode)
                    } label: {
                        if model.translationMode == mode {
                            Label(translationModeTitle(mode), systemImage: "checkmark")
                        } else {
                            Text(translationModeTitle(mode))
                        }
                    }
                }
            }
        }
    }

    private func translationModeTitle(_ mode: NovelTranslationMode) -> String {
        switch mode {
        case .original: return L10n.novelOriginalOnly
        case .translated: return L10n.novelTranslationOnly
        case .bilingual: return L10n.novelBilingualView
        }
    }

    private var moreMenu: some View {
        readerMenu("ellipsis", label: L10n.novelMore) {
            Menu {
                readerSettingsMenu
            } label: {
                Label(L10n.novelReaderSettings, systemImage: "gearshape")
            }
            if let url = URL(string: PixivUrls.novelPage(model.shown.id)) {
                Button {
                    WebBrowserPolicy.openExternal(url)
                } label: {
                    Label(L10n.commonOpenInBrowser, systemImage: "safari")
                }
                Button {
                    UIPasteboard.general.string = url.absoluteString
                    Haptics.shared.impact(.light)
                } label: {
                    Label(L10n.commonCopyLink, systemImage: "link")
                }
                ShareLink(item: url) {
                    Label(L10n.commonShare, systemImage: "square.and.arrow.up")
                }
            }
        }
    }

    /// 滚动时延迟落盘断点：拖动过程中只更新内存中的位置，停止约 1.2 秒后再写一次历史记录。
    private func scheduleProgressSave(_ paragraph: Int) {
        pendingSaveParagraph = paragraph
        scrollSaveTask?.cancel()
        scrollSaveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            flushPendingProgress()
        }
    }

    /// 分页翻页后延迟落盘，连续翻页只保存最后停留的页。
    private func schedulePageProgressSave() {
        scrollSaveTask?.cancel()
        scrollSaveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled, settings.style.paged else { return }
            model.saveProgress()
            scrollSaveTask = nil
        }
    }

    private func flushPendingProgress() {
        scrollSaveTask?.cancel()
        scrollSaveTask = nil
        if settings.style.paged {
            model.saveProgress()
            return
        }
        guard let paragraph = pendingSaveParagraph else { return }
        pendingSaveParagraph = nil
        model.saveProgress(paragraph: paragraph)
    }

    private var isAtTop: Bool {
        settings.style.paged ? model.currentPage == 0 : scrollAtTop
    }

    private func revealChromeAtTop() {
        hideChromeTask?.cancel()
        hideChromeTask = nil
        guard !chrome else { return }
        withAnimation(chromeShowAnimation) { chrome = true }
    }

    private func hideChromeImmediately() {
        hideChromeTask?.cancel()
        hideChromeTask = nil
        guard chrome else { return }
        withAnimation(chromeHideAnimation) { chrome = false }
    }

    private func scheduleAutoHide(after seconds: Double = 1.4) {
        hideChromeTask?.cancel()
        guard chrome, !isAtTop else { return }
        hideChromeTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, chrome, !model.translating, !draggingSlider, !isAtTop else { return }
            withAnimation(chromeHideAnimation) { chrome = false }
        }
    }

    private var chromeShowAnimation: Animation {
        .spring(response: 0.36, dampingFraction: 0.82, blendDuration: 0)
    }

    private var chromeHideAnimation: Animation {
        .easeIn(duration: 0.24)
    }

    private func toggleChrome() {
        if chrome {
            hideChromeTask?.cancel()
            withAnimation(chromeHideAnimation) { chrome = false }
        } else {
            withAnimation(chromeShowAnimation) { chrome = true }
            scheduleAutoHide(after: 4.0)
        }
    }

    private func handleTap(fraction: CGFloat) {
        guard settings.style.paged else {
            toggleChrome()
            return
        }
        if fraction < 0.26 {
            turnPage(by: -1)
        } else if fraction > 0.74 {
            turnPage(by: 1)
        } else {
            toggleChrome()
        }
    }

    private func turnPage(by delta: Int) {
        if settings.style.paged {
            let target = model.currentPage + delta
            guard model.layout.pages.indices.contains(target) else { return }
            withAnimation(.easeInOut(duration: 0.18)) {
                model.currentPage = target
            }
            if !isAtTop {
                hideChromeImmediately()
            }
        } else {
            let target = model.currentBlock + (delta > 0 ? 1 : -1)
            jump(toBlock: max(0, target), paged: false)
        }
        if !settings.style.paged {
            scheduleAutoHide(after: 1.4)
        }
    }

    private func seek(to fraction: Double) {
        if settings.style.paged {
            let count = model.layout.pages.count
            guard count > 1 else { return }
            let page = Int((fraction * Double(count - 1)).rounded())
            model.currentPage = min(max(page, 0), count - 1)
        } else {
            let para = Int((fraction * Double(max(model.lines.count - 1, 1))).rounded())
            jump(toParagraph: para)
        }
    }

    private func jump(toBlock block: Int, paged: Bool) {
        if paged {
            if let page = model.pageForChapter(blockIndex: block) {
                model.currentPage = page
            }
        } else {
            let location = model.layout.scrollBlockRanges[block]?.location
            scrollTarget = location
            scrollToken += 1
            model.currentBlock = block
            scrollAtTop = location == 0
            if scrollAtTop {
                revealChromeAtTop()
            }
        }
    }

    private func jump(toParagraph paragraph: Int) {
        if settings.style.paged {
            if let page = model.pageForParagraph(paragraph) {
                model.currentPage = page
            }
            return
        }
        guard let location = model.layout.scrollParagraphRanges[paragraph]?.location else { return }
        scrollTarget = location
        scrollToken += 1
        lastScrollParagraph = paragraph
        scrollAtTop = location == 0
        if scrollAtTop {
            revealChromeAtTop()
        }
        if let block = model.blockIndex(forParagraph: paragraph) {
            model.currentBlock = block
        }
    }

    private func handleLink(_ url: URL) {
        if url.scheme == "pexiov-jump" {
            if let page = Int(url.host ?? url.path.replacingOccurrences(of: "/", with: "")) {
                if let block = NovelBlocks.blockIndexForSectionPage(model.blocks, sectionPage: page) {
                    jump(toBlock: block, paged: settings.style.paged)
                }
            }
            return
        }
        if url.scheme == "pexiov-image" {
            let id = (url.host ?? url.path.replacingOccurrences(of: "/", with: ""))
                .removingPercentEncoding ?? ""
            openInlineImage(id)
            return
        }
        UIApplication.shared.open(url)
    }

    private func openInlineImage(_ imageId: String) {
        let images = model.orderedReaderImages()
        var candidates: [String] = [imageId]
        if let embedded = model.embeddedImages[imageId] {
            candidates.append(embedded.id)
        }
        if let dash = imageId.firstIndex(of: "-") {
            let base = String(imageId[..<dash])
            if let embedded = model.embeddedImages[base] {
                candidates.append(embedded.id)
            } else {
                candidates.append(base)
            }
        }
        guard let start = images.firstIndex(where: { candidates.contains($0.id) }) else { return }
        let urls = images.map { $0.originalUrl.isEmpty ? $0.displayUrl : $0.originalUrl }
        let thumbs = images.map(\.displayUrl)
        let spec = ViewerSpec(
            urls: urls,
            startIndex: start,
            aspectRatio: images[start].aspectRatio,
            thumbs: thumbs,
            illustId: 0,
            isManga: false
        )
        router.push(.viewer(spec))
    }

    private func rebuildIfNeeded(size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        let hasLayout = settings.style.paged ? !model.layout.pages.isEmpty : model.layout.scrollText.length > 0
        if size == lastBuildSize, !model.blocks.isEmpty, hasLayout,
           settings.style == lastBuiltStyle,
           model.translationMode == lastBuiltTranslationMode,
           model.translationRevision == lastBuiltTranslationRevision,
           model.imagesRevision == lastBuiltImagesRevision {
            return
        }
        let wasPaged = lastBuiltPaged
        let anchorParagraph = model.layout.pages.first(where: { $0.id == model.currentPage })?.paragraphIndex
        lastBuildSize = size
        lastBuiltStyle = settings.style
        lastBuiltTranslationMode = model.translationMode
        lastBuiltTranslationRevision = model.translationRevision
        lastBuiltImagesRevision = model.imagesRevision
        model.rebuild(style: settings.style, size: size, appDark: isAppDark)
        lastBuiltPaged = settings.style.paged
        #if DEBUG
        if UserDefaults.standard.object(forKey: "pexiovReaderPage") != nil {
            model.currentPage = max(0, UserDefaults.standard.integer(forKey: "pexiovReaderPage"))
        }
        #endif
        if settings.style.paged {
            if wasPaged == false, lastScrollParagraph >= 0,
               let page = model.pageForParagraph(lastScrollParagraph) {
                model.currentPage = page
            }
            lastScrollParagraph = -1
            restoreIfNeeded()
        } else if !didRestoreScroll {
            didRestoreScroll = true
            scrollAtTop = true
            let target = model.restorePage() ?? (lastScrollParagraph >= 0 ? lastScrollParagraph : anchorParagraph)
            if let target {
                lastScrollParagraph = target
                if let block = model.blockIndex(forParagraph: target) {
                    model.currentBlock = block
                }
                if let location = model.layout.scrollParagraphRanges[target]?.location {
                    scrollTarget = location
                    scrollToken += 1
                    scrollAtTop = location == 0
                }
                sliderValue = model.lines.isEmpty ? 0 : Double(target) / Double(max(model.lines.count - 1, 1))
            }
        } else if wasPaged == true, let anchorParagraph {
            lastScrollParagraph = anchorParagraph
            if let block = model.blockIndex(forParagraph: anchorParagraph) {
                model.currentBlock = block
            }
            if let location = model.layout.scrollParagraphRanges[anchorParagraph]?.location {
                scrollTarget = location
                scrollToken += 1
                scrollAtTop = location == 0
            }
            sliderValue = progressFraction
        } else {
            let target = lastScrollParagraph >= 0 ? lastScrollParagraph : anchorParagraph
            if let target, let location = model.layout.scrollParagraphRanges[target]?.location {
                scrollTarget = location
                scrollToken += 1
                scrollAtTop = location == 0
            }
            sliderValue = progressFraction
        }
    }

    private func restoreIfNeeded() {
        guard settings.style.paged, !model.layout.pages.isEmpty else { return }
        if let page = model.restorePage() {
            model.currentPage = page
        }
        sliderValue = progressFraction
    }
}

private enum ReaderChrome {
    static let top: CGFloat = 54
    static let bottom: CGFloat = 142
}

private struct NovelTextPageView: UIViewRepresentable {
    let attributed: NSAttributedString
    let scrollable: Bool
    let insets: UIEdgeInsets
    let palette: NovelReaderPalette
    let onTap: (CGFloat) -> Void
    let onLink: (URL) -> Void
    var onScrollCharacter: ((Int) -> Void)? = nil
    var onUserScroll: (() -> Void)? = nil
    var onScrollAtTop: ((Bool) -> Void)? = nil
    var jumpLocation: Int? = nil
    var jumpToken: Int = 0

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = scrollable
        view.backgroundColor = palette.background
        view.isOpaque = true
        view.contentInsetAdjustmentBehavior = .never
        view.textContainer.lineFragmentPadding = 0
        view.textContainerInset = insets
        view.textContainer.widthTracksTextView = true
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.showsVerticalScrollIndicator = false
        view.showsHorizontalScrollIndicator = false
        view.dataDetectorTypes = []
        view.layoutManager.allowsNonContiguousLayout = false
        view.attributedText = attributed
        context.coordinator.lastAppliedText = attributed
        view.delegate = context.coordinator
        view.linkTextAttributes = [
            .foregroundColor: UIColor(red: 0.231, green: 0.510, blue: 0.965, alpha: 1),
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        if view.textContainerInset != insets {
            view.textContainerInset = insets
        }
        if view.backgroundColor != palette.background {
            view.backgroundColor = palette.background
        }
        if view.isScrollEnabled != scrollable {
            view.isScrollEnabled = scrollable
        }
        // 内容对象只在排版重建时更换，用引用判断代替整段富文本逐字比较。
        if context.coordinator.lastAppliedText !== attributed {
            context.coordinator.lastAppliedText = attributed
            context.coordinator.lastReportedCharacter = -1
            view.attributedText = attributed
        }
        if scrollable, context.coordinator.lastJumpToken != jumpToken, let location = jumpLocation {
            context.coordinator.lastJumpToken = jumpToken
            context.coordinator.scroll(view: view, to: location)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: NovelTextPageView
        var lastJumpToken = 0
        var lastAppliedText: NSAttributedString?
        var lastReportedCharacter = -1
        var lastReportedTop = true

        init(parent: NovelTextPageView) {
            self.parent = parent
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            guard parent.scrollable else { return }
            parent.onUserScroll?()
        }

        // 拖动与惯性滚动期间不回调 SwiftUI：工具条已隐藏，进度不可见。
        // 等手势结束（或点击屏幕）再一次性同步段落、进度与断点，避免滚动中重算视图。
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard parent.scrollable else { return }
            reportTopIfNeeded(in: scrollView)
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            guard !decelerate, parent.scrollable, let textView = scrollView as? UITextView else { return }
            reportCharacter(in: textView)
            reportTop(in: textView)
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            guard parent.scrollable, let textView = scrollView as? UITextView else { return }
            reportCharacter(in: textView)
            reportTop(in: textView)
        }

        private func reportCharacter(in textView: UITextView) {
            let y = max(0, textView.contentOffset.y)
            let index = textView.layoutManager.characterIndex(
                for: CGPoint(x: 0, y: y),
                in: textView.textContainer,
                fractionOfDistanceBetweenInsertionPoints: nil
            )
            guard index != lastReportedCharacter else { return }
            lastReportedCharacter = index
            // 推迟到本轮 UIKit/SwiftUI 更新结束后再改状态，避免在视图更新中回写触发死循环。
            let callback = parent.onScrollCharacter
            DispatchQueue.main.async { [weak self] in
                guard let self, self.parent.scrollable else { return }
                callback?(index)
            }
        }

        private func reportTopIfNeeded(in scrollView: UIScrollView) {
            let top = scrollView.contentOffset.y <= 6
            guard top != lastReportedTop else { return }
            lastReportedTop = top
            notifyTop(top)
        }

        private func reportTop(in scrollView: UIScrollView) {
            let top = scrollView.contentOffset.y <= 6
            lastReportedTop = top
            notifyTop(top)
        }

        private func notifyTop(_ top: Bool) {
            let callback = parent.onScrollAtTop
            DispatchQueue.main.async { [weak self] in
                guard let self, self.parent.scrollable else { return }
                callback?(top)
            }
        }

        func textView(
            _ textView: UITextView,
            primaryActionFor textItem: UITextItem,
            defaultAction: UIAction
        ) -> UIAction? {
            if case let .link(url) = textItem.content {
                parent.onLink(url)
                return nil
            }
            return defaultAction
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            true
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? UITextView else { return }
            let point = gesture.location(in: view)
            let textPoint = CGPoint(
                x: max(0, point.x - view.textContainerInset.left),
                y: max(0, point.y - view.textContainerInset.top + (view.isScrollEnabled ? view.contentOffset.y : 0))
            )
            let index = view.layoutManager.characterIndex(
                for: textPoint,
                in: view.textContainer,
                fractionOfDistanceBetweenInsertionPoints: nil
            )
            if view.attributedText.length > 0,
               view.attributedText.attribute(.link, at: min(index, view.attributedText.length - 1), effectiveRange: nil) != nil {
                return
            }
            if parent.scrollable {
                reportCharacter(in: view)
                reportTop(in: view)
            }
            parent.onTap(point.x / max(view.bounds.width, 1))
        }

        func scroll(view: UITextView, to location: Int) {
            guard location >= 0, location < view.attributedText.length else { return }
            let range = NSRange(location: location, length: 0)
            let glyph = view.layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let rect = view.layoutManager.boundingRect(forGlyphRange: glyph, in: view.textContainer)
            let y = max(0, rect.minY)
            view.setContentOffset(CGPoint(x: 0, y: y), animated: false)
        }
    }
}
