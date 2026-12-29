import SwiftUI
import UIKit
import PexiovCore

/// 全屏看图 / 漫画阅读（对应原版 `ImageViewerScreen.kt`）：
/// - 侧翻：左右翻页（单指横滑且未放大时交给 ScrollView paging）；双击 1x ↔ 2.5x，捏合 1x–6x，放大后拖动平移。
/// - 竖读：纵向连续滚动，一屏接一屏往下看（单页强制横向居中）。
/// 顶栏：关闭 / 保存（当前页、全部）/ 漫画翻译 / 方向切换 / 缩略图条；底部页码角标与漫画工具栏。
@MainActor
struct ImageViewerScreen: View {
    let urls: [String]
    var startIndex: Int = 0
    var aspectRatio: CGFloat = 0
    var thumbs: [String] = []
    var illustId: Int64 = 0
    var zoomSourceID: String? = nil
    var isManga: Bool = false
    var autoTranslate: Bool = false

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovTransitionNamespace) private var zoomNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var ai = AiSettings.shared

    @State private var chromeVisible = true
    @State private var showThumbs = false
    @State private var saving = false
    @State private var saveState: String?
    @State private var showPagePicker = false
    @State private var pickerSelection: Set<Int> = []
    @State private var scrollID: Int?
    @State private var didApplyInitialScroll = false
    @State private var zoomedPages: Set<Int> = []
    @State private var pageRatios: [Int: CGFloat] = [:]
    @State private var dismissOffset: CGFloat = 0
    @State private var isDismissDragging = false
    @State private var isDismissing = false

    // 漫画逐页 AI 翻译（视觉模型 + 本机 MangaInk 排字）
    @State private var showTranslated = false
    @State private var mangaProgress: TranslationProgress
    @State private var missedPlans: [Int: MangaPlanBox] = [:]
    @State private var mangaCacheReady = false
    @State private var mangaStoreAvailable = false
    @State private var mangaSaved = true
    @State private var mangaPaused = false
    @State private var translateTask: Task<Void, Never>?
    @State private var translateToken = UUID()
    @State private var showMangaAlert = false
    @State private var mangaAlertText = ""
    @StateObject private var toast = ToastPresenter()

    private var pages: [String] {
        urls.isEmpty ? [""] : urls
    }

    private var thumbsResolved: [String] {
        thumbs.count == pages.count ? thumbs : pages
    }

    /// 单页不竖读：横向 pager 里 Fit 才是居中的；多页才按用户设置（竖读 / 侧翻）。
    private var vertical: Bool {
        pages.count > 1 && settings.readMode == 1
    }

    private func ratio(for index: Int) -> CGFloat {
        if let value = pageRatios[index], value > 0.05 {
            return min(max(value, 0.2), 5.0)
        }
        return aspectRatio > 0.05 ? min(max(aspectRatio, 0.2), 5.0) : 0.7
    }

    private func reportRatio(_ index: Int, _ ratio: CGFloat) {
        guard ratio > 0.05, ratio <= 5.0 else { return }
        if let old = pageRatios[index], abs(old - ratio) < 0.01 { return }
        pageRatios[index] = ratio
    }

    private func setZoomed(_ index: Int, _ zoomed: Bool) {
        if zoomed {
            zoomedPages.insert(index)
        } else {
            zoomedPages.remove(index)
        }
    }

    private var clampedStart: Int {
        min(max(startIndex, 0), max(pages.count - 1, 0))
    }

    private var currentPage: Int {
        let raw = scrollID ?? clampedStart
        return min(max(raw, 0), max(pages.count - 1, 0))
    }

    private var isTranslating: Bool { translateTask != nil }

    private var canPullToDismiss: Bool {
        !vertical && !showPagePicker && !showMangaAlert && !zoomedPages.contains(currentPage) && !isDismissing
    }

    private var dismissProgress: CGFloat {
        min(max(dismissOffset / 280, 0), 1)
    }

    private var dismissBackdropOpacity: Double {
        max(0, 1 - Double(dismissProgress) * 0.72)
    }

    private var dismissScale: CGFloat {
        reduceMotion ? 1 : max(0.86, 1 - dismissProgress * 0.14)
    }

    private var dismissChromeOpacity: Double {
        max(0, 1 - Double(dismissProgress) * 2.2)
    }

    private var currentLine: String? {
        mangaProgress.lines.indices.contains(currentPage) ? mangaProgress.lines[currentPage] : nil
    }

    private var cacheKey: MangaCacheKey {
        MangaCacheKey(
            illustId: illustId,
            pages: pages,
            language: ai.targetLang,
            rules: ai.activeRules,
            isManga: isManga
        )
    }

    private var autoTranslateKey: MangaAutoKey {
        let line = currentLine
        return MangaAutoKey(
            show: showTranslated,
            current: currentPage,
            cacheReady: mangaCacheReady,
            available: mangaStoreAvailable,
            translating: isTranslating,
            paused: mangaPaused,
            ready: ai.isReady,
            profile: "\(ai.profile.slot.rawValue)|\(ai.profile.endpoint)|\(ai.profile.model)|\(ai.noThinking)|\(ai.targetLang)|\(ai.activeRules)",
            linePresent: line != nil,
            issue: mangaProgress.issues[currentPage]?.rawValue,
            pageCount: pages.count
        )
    }

    init(
        urls: [String],
        startIndex: Int = 0,
        aspectRatio: CGFloat = 0,
        thumbs: [String] = [],
        illustId: Int64 = 0,
        zoomSourceID: String? = nil,
        isManga: Bool = false,
        autoTranslate: Bool = false
    ) {
        self.urls = urls
        self.startIndex = startIndex
        self.aspectRatio = aspectRatio
        self.thumbs = thumbs
        self.illustId = illustId
        self.zoomSourceID = zoomSourceID
        self.isManga = isManga
        let resolved = urls.isEmpty ? [""] : urls
        let start = min(max(startIndex, 0), max(resolved.count - 1, 0))
        _scrollID = State(initialValue: start)
        _mangaProgress = State(initialValue: TranslationProgress(count: resolved.count))
        _showTranslated = State(initialValue: autoTranslate && isManga)
    }

    var body: some View {
        GeometryReader { geo in
            let pageW = geo.size.width
            let pageH = geo.size.height
            ZStack {
                Color.black
                    .opacity(dismissBackdropOpacity)
                    .ignoresSafeArea()

                Group {
                    if vertical {
                        verticalReader(pageW: pageW, pageH: pageH)
                    } else {
                        horizontalReader(pageW: pageW, pageH: pageH)
                    }
                }
                .offset(y: dismissOffset)
                .scaleEffect(dismissScale)
                .simultaneousGesture(pullToDismissGesture)

                // 顶栏
                if chromeVisible {
                    topChrome
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, metrics.safeTop)
                        .opacity(dismissChromeOpacity)
                        .transition(.opacity)
                }

                // 缩略图条
                if showThumbs && pages.count > 1 {
                    thumbnailStrip
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, metrics.safeBottom)
                        .opacity(dismissChromeOpacity)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // 漫画翻译工具栏：跟随图片，轻点画面可单独隐藏
                if isManga && showTranslated && chromeVisible && !showThumbs && saveState == nil {
                    mangaToolbar
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, metrics.safeBottom + 12)
                        .opacity(dismissChromeOpacity)
                        .transition(.opacity)
                }

                // 底部状态：保存进度优先，其次页码 + 方向
                if let bottomText,
                   (chromeVisible && !(isManga && showTranslated) && !showThumbs) || saveState != nil {
                    Text(bottomText)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.black.opacity(0.42)))
                        .padding(.bottom, (showThumbs ? 86 : 24) + metrics.safeBottom)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .opacity(dismissChromeOpacity)
                        .allowsHitTesting(false)
                }

                if showPagePicker {
                    pagePickerOverlay
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.25), value: chromeVisible)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.25), value: showThumbs)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.2), value: showPagePicker)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .onChange(of: scrollID) { oldValue, newValue in
            // 横向翻页落定给一次轻触感；竖读连续滚动不触发。
            if !vertical, let oldValue, let newValue, oldValue != newValue {
                Haptics.shared.select()
            }
        }
        .onChange(of: settings.readMode) { _, _ in
            zoomedPages = []
            resetDismissState(animated: false)
        }
        .onChange(of: zoomedPages.contains(currentPage)) { _, zoomed in
            if zoomed { resetDismissState(animated: false) }
        }
        .onChange(of: showPagePicker) { _, shown in
            if shown { resetDismissState(animated: false) }
        }
        .task {
            // `.scrollPosition(id:)` 的初值不会自动滚到位；先清空再设置目标页（与 MainContainer 分页器一致）。
            guard !didApplyInitialScroll else { return }
            let target = clampedStart
            guard target != 0 else {
                didApplyInitialScroll = true
                return
            }
            await Task.yield()
            scrollID = nil
            try? await Task.sleep(nanoseconds: 20_000_000)
            guard !Task.isCancelled else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                scrollID = target
            }
            didApplyInitialScroll = true
        }
        .task(id: cacheKey) {
            await loadMangaCache()
        }
        .task(id: autoTranslateKey) {
            await autoTranslateIfNeeded()
        }
        .onDisappear {
            translateTask?.cancel()
        }
        .zoomNavigationTransition(sourceID: zoomSourceID, namespace: zoomNamespace)
        .modifier(ToastOverlay(presenter: toast))
        .alert(mangaAlertText, isPresented: $showMangaAlert) {
            Button(L10n.commonSetUp) {
                showMangaAlert = false
                router.push(.aiSettings)
            }
            Button(L10n.commonCancel, role: .cancel) {}
        }
    }

    private var bottomText: String? {
        if let saveState { return saveState }
        guard pages.count > 1 else { return nil }
        return "\(currentPage + 1) / \(pages.count)"
            + (vertical ? L10n.commonVerticalScroll : L10n.commonHorizontalPaging)
    }

    // MARK: - 阅读器

    private func lettering(for index: Int) -> String? {
        guard showTranslated, isManga, mangaProgress.lines.indices.contains(index) else { return nil }
        return mangaProgress.lines[index]
    }

    private func recordMissed(_ index: Int, _ plan: MangaPlan?) {
        missedPlans[index] = MangaPlanBox(plan: plan)
    }

    @ViewBuilder
    private func horizontalReader(pageW: CGFloat, pageH: CGFloat) -> some View {
        let pageMaxPixel = Int(max(pageW, pageH) * displayScale)
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) {
                ForEach(pages.indices, id: \.self) { index in
                    ZoomablePage(
                        url: pages[index],
                        pageMaxPixel: pageMaxPixel,
                        lettering: lettering(for: index),
                        width: pageW,
                        height: pageH,
                        onMissed: { plan in recordMissed(index, plan) },
                        onRatio: { ratio in reportRatio(index, ratio) },
                        onZoomChange: { zoomed in setZoomed(index, zoomed) },
                        onToggleChrome: toggleChrome
                    )
                    .frame(width: pageW, height: pageH)
                    .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $scrollID)
        .scrollDisabled(zoomedPages.contains(currentPage))
    }

    @ViewBuilder
    private func verticalReader(pageW: CGFloat, pageH: CGFloat) -> some View {
        // 竖向页高会随按页比例变化；图片最大像素固定按屏幕视口，避免比例回报后触发二次重载。
        let pageMaxPixel = Int(max(pageW, pageH) * displayScale)
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 0) {
                ForEach(pages.indices, id: \.self) { index in
                    let pageHeight = max(120, pageW / ratio(for: index))
                    ZoomablePage(
                        url: pages[index],
                        pageMaxPixel: pageMaxPixel,
                        lettering: lettering(for: index),
                        width: pageW,
                        height: pageHeight,
                        onMissed: { plan in recordMissed(index, plan) },
                        onRatio: { ratio in reportRatio(index, ratio) },
                        onZoomChange: { zoomed in setZoomed(index, zoomed) },
                        onToggleChrome: toggleChrome
                    )
                    .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $scrollID)
        .scrollDisabled(!zoomedPages.isEmpty)
    }

    private func toggleChrome() {
        chromeVisible.toggle()
    }

    private func goTo(_ index: Int) {
        let target = min(max(index, 0), max(pages.count - 1, 0))
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.25)) {
            scrollID = target
        }
    }

    private var pullToDismissGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard canPullToDismiss else {
                    if isDismissDragging || dismissOffset != 0 {
                        resetDismissState(animated: false)
                    }
                    return
                }
                if !isDismissDragging {
                    let dx = abs(value.translation.width)
                    let dy = value.translation.height
                    guard dy > 10, dy > dx * 1.5, dx < 24 else { return }
                    isDismissDragging = true
                }
                dismissOffset = max(0, value.translation.height)
            }
            .onEnded { value in
                guard isDismissDragging else { return }
                let shouldDismiss = canPullToDismiss && (
                    dismissOffset > 110 || value.predictedEndTranslation.height > 220
                )
                isDismissDragging = false
                if shouldDismiss {
                    isDismissing = true
                    Haptics.shared.impact(.light)
                    router.pop()
                } else {
                    resetDismissState(animated: true)
                }
            }
    }

    private func resetDismissState(animated: Bool) {
        isDismissDragging = false
        guard dismissOffset != 0 else { return }
        if animated {
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.28, dampingFraction: 0.85)) {
                dismissOffset = 0
            }
        } else {
            dismissOffset = 0
        }
    }

    // MARK: - 顶栏 / 缩略图条

    private var topChrome: some View {
        HStack(spacing: 8) {
            RoundIconButton(systemName: "xmark", label: L10n.commonClose) {
                router.pop()
            }
            Spacer()
            Menu {
                Button(L10n.commonSaveCurrentPagePage(String(describing: currentPage + 1))) {
                    savePages([currentPage])
                }
                if pages.count > 1 {
                    Button(L10n.commonSelectPagesToDownload) {
                        pickerSelection = [currentPage]
                        showThumbs = false
                        showPagePicker = true
                    }
                    Button(L10n.commonSaveAllPages(pages.count)) {
                        savePages(Array(pages.indices))
                    }
                }
            } label: {
                roundIconLabel(systemName: "arrow.down.to.line")
            }
            .accessibilityLabel(L10n.aiSave)

            if isManga {
                RoundIconButton(
                    systemName: "character.book.closed",
                    label: L10n.detailMangaTranslation,
                    tint: showTranslated ? Color(hex: 0x8AB4FF) : .white
                ) {
                    showThumbs = false
                    showTranslated.toggle()
                    if showTranslated { mangaPaused = false }
                }
            }

            if pages.count > 1 {
                RoundIconButton(
                    systemName: vertical ? "arrow.left.arrow.right" : "arrow.up.arrow.down",
                    label: vertical ? L10n.commonSwitchToHorizontalPaging : L10n.commonSwitchToVerticalScrolling
                ) {
                    settings.updateReadMode(vertical ? 0 : 1)
                }
                RoundIconButton(
                    systemName: "square.grid.2x2",
                    label: showThumbs ? L10n.commonHideThumbnails : L10n.commonShowThumbnails
                ) {
                    showThumbs.toggle()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var thumbnailStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(thumbsResolved.indices, id: \.self) { index in
                    let selected = index == currentPage
                    Button {
                        goTo(index)
                        showThumbs = false
                    } label: {
                        RemoteImage(url: thumbsResolved[index], contentMode: .fill, maxPixel: Int(60 * displayScale)) {
                            Color.black.opacity(0.4)
                        }
                        .frame(width: 44, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color.white, lineWidth: selected ? 2 : 0)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.commonPage(String(describing: index + 1)))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(height: 76)
        .background(Color.black.opacity(0.72))
    }

    private func roundIconLabel(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: 38, height: 38)
            .background(Circle().fill(Color.black.opacity(0.42)))
            .contentShape(Circle())
    }

    // MARK: - 漫画翻译

    private var mangaStatusText: String {
        let line = currentLine
        let issue = mangaProgress.issues[currentPage]
        let box = missedPlans[currentPage]
        let plan = box?.plan
        let rendering = box == nil
        if !mangaCacheReady { return L10n.commonLoadingTranslation }
        if !mangaStoreAvailable { return L10n.commonICouldnTReadThe }
        if isTranslating {
            return "\(L10n.fanboxTranslating) \(mangaProgress.done)/\(mangaProgress.lines.count)"
        }
        if let issue { return issue.label }
        if line != nil && rendering { return L10n.commonLoadingTranslation }
        if line != nil && plan == nil { return L10n.commonCouldNotPlaceTextShowing }
        if line != nil && plan?.incomplete == true { return L10n.commonSomeTextLeftUnchanged }
        if line == "[]" { return L10n.commonNoDialogueFound }
        if line != nil { return L10n.commonTypeset }
        if !ai.isReady { return L10n.commonNotSetUp }
        return L10n.commonPending
    }

    private var mangaToolbar: some View {
        let line = currentLine
        let issue = mangaProgress.issues[currentPage]
        let plan = missedPlans[currentPage]?.plan
        let translateTitle: String
        if issue != nil {
            translateTitle = L10n.commonRetryThisPage
        } else if line != nil {
            translateTitle = L10n.commonRetranslate
        } else {
            translateTitle = L10n.commonTranslateThisPage
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text("\(currentPage + 1)/\(pages.count)   ·   \(mangaStatusText)")
                .font(.system(size: 13))
                .foregroundStyle(Color.white)
            if !mangaSaved {
                Text(L10n.commonCouldnTSaveProgressYou)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.7))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    mangaAction(L10n.commonOriginal2) {
                        showTranslated = false
                    }
                    if isTranslating {
                        mangaAction(L10n.commonCancelTranslation) {
                            mangaPaused = true
                            translateTask?.cancel()
                        }
                    } else {
                        if mangaStoreAvailable && ai.isReady {
                            if line != nil, let plan, plan.incomplete {
                                mangaAction(L10n.commonFillGaps) {
                                    startMangaTranslation(only: currentPage, repair: plan)
                                }
                            }
                            mangaAction(translateTitle) {
                                startMangaTranslation(only: currentPage)
                            }
                            if !mangaProgress.complete, pages.count > 1 {
                                mangaAction(L10n.commonTranslateAllPages) {
                                    startMangaTranslation(only: nil)
                                }
                            }
                        }
                        mangaAction(L10n.commonSwitchEngine) {
                            router.push(.aiSettings)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(0.8))
        )
        .padding(.horizontal, 12)
    }

    private func mangaAction(_ label: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(Color(hex: 0x8AB4FF))
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func loadMangaCache() async {
        guard isManga, !pages.isEmpty else {
            mangaCacheReady = false
            return
        }
        translateToken = UUID()
        translateTask?.cancel()
        translateTask = nil
        missedPlans.removeAll()
        mangaCacheReady = false
        let key = cacheKey
        let available = MangaTranslationCache.prepare()
        let snapshot = available
            ? MangaTranslationCache.load(
                illustId: key.illustId,
                pages: key.pages,
                lang: key.language,
                rules: key.rules
            )
            : nil
        guard !Task.isCancelled else { return }
        mangaStoreAvailable = available
        mangaProgress = snapshot ?? TranslationProgress(count: key.pages.count)
        mangaPaused = false
        mangaSaved = true
        mangaCacheReady = true
    }

    private func canAutoTranslateCurrentPage() -> Bool {
        guard showTranslated, isManga, mangaCacheReady, mangaStoreAvailable,
              !mangaPaused, translateTask == nil, ai.isReady else { return false }
        guard pages.indices.contains(currentPage) else { return false }
        return currentLine == nil && mangaProgress.issues[currentPage] == nil
    }

    private func autoTranslateIfNeeded() async {
        guard canAutoTranslateCurrentPage() else { return }
        try? await Task.sleep(for: .milliseconds(180))
        guard !Task.isCancelled, canAutoTranslateCurrentPage() else { return }
        startMangaTranslation(only: currentPage)
    }

    private func startMangaTranslation(only: Int?, repair: MangaPlan? = nil) {
        guard isManga, mangaStoreAvailable else { return }
        if translateTask != nil || (only == nil && mangaProgress.complete) { return }
        guard ai.isReady else {
            mangaAlertText = L10n.commonEnableTranslationAndSetUp
            showMangaAlert = true
            return
        }
        let engine = ai.snapshot()
        let rules = ai.activeRules
        let language = ai.targetLang
        let snapshotPages = pages
        let snapshotIllustId = illustId
        mangaPaused = false
        let previous = mangaProgress
        let token = UUID()
        translateToken = token
        var before = mangaProgress
        if before.lines.count != snapshotPages.count {
            before = TranslationProgress(count: snapshotPages.count)
        }
        if let only, before.lines.indices.contains(only) {
            before.lines[only] = nil
        }
        translateTask = Task { @MainActor in
            do {
                try await MangaTranslator.translatePages(
                    pages: snapshotPages,
                    initial: before,
                    engine: engine,
                    rules: rules,
                    language: language,
                    only: only,
                    repair: repair
                ) { snapshot in
                    guard translateToken == token else { return }
                    let keepOld: Bool
                    if let only, previous.lines.indices.contains(only),
                       snapshot.lines.indices.contains(only),
                       snapshot.lines[only] == nil, previous.lines[only] != nil {
                        keepOld = true
                    } else {
                        keepOld = false
                    }
                    let persisted: Bool
                    if keepOld {
                        persisted = true
                    } else {
                        persisted = MangaTranslationCache.save(
                            illustId: snapshotIllustId,
                            pages: snapshotPages,
                            lang: language,
                            rules: rules,
                            progress: snapshot
                        )
                    }
                    if keepOld {
                        toast.show(L10n.commonRetryFailedPreviousTranslationKept)
                    } else {
                        if let only, previous.lines.indices.contains(only),
                           snapshot.lines.indices.contains(only),
                           previous.lines[only] != snapshot.lines[only] {
                            missedPlans.removeValue(forKey: only)
                        }
                        mangaProgress = snapshot
                    }
                    mangaSaved = persisted
                }
            } catch is CancellationError {
                // 用户取消或离开页面：保留最后一次断点
            } catch {
                guard translateToken == token else { return }
                mangaPaused = true
                toast.show(L10n.commonTranslationStoppedCheckTheCurrent)
            }
            if translateToken == token {
                translateTask = nil
            }
        }
    }

    // MARK: - 保存

    /// 选择页码下载：缩略图网格多选，确认后保存所选页到相册（对应原版 `DownloadPagePicker`）。
    private var pagePickerOverlay: some View {
        let thumbs = thumbsResolved
        let allSelected = pickerSelection.count == pages.count
        let columns = [GridItem(.adaptive(minimum: 72), spacing: 8)]
        return ZStack {
            Color.black.opacity(0.48)
                .ignoresSafeArea()
                .onTapGesture { showPagePicker = false }
            VStack(spacing: 14) {
                HStack(alignment: .center, spacing: 8) {
                    Text(L10n.commonSelectPagesToDownload)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        Haptics.shared.impact(.light)
                        pickerSelection = allSelected ? [] : Set(pages.indices)
                    } label: {
                        Text(allSelected ? L10n.commonDeselectAll : L10n.commonSelectAll)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(hex: 0x8AB4FF))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(0..<pages.count, id: \.self) { index in
                            let checked = pickerSelection.contains(index)
                            Button {
                                Haptics.shared.impact(.light)
                                if checked {
                                    pickerSelection.remove(index)
                                } else {
                                    pickerSelection.insert(index)
                                }
                            } label: {
                                ZStack(alignment: .bottomLeading) {
                                    Color.clear
                                        .aspectRatio(0.8, contentMode: .fit)
                                        .overlay {
                                            RemoteImage(
                                                url: thumbs.indices.contains(index) ? thumbs[index] : "",
                                                contentMode: .fill,
                                                maxPixel: Int(80 * displayScale)
                                            ) {
                                                Color.white.opacity(0.12)
                                            }
                                        }
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(
                                                    checked ? Color(hex: 0x8AB4FF) : Color.white.opacity(0.16),
                                                    lineWidth: checked ? 2.5 : 0.8
                                                )
                                        )
                                    Text(checked ? "✓ \(index + 1)" : "\(index + 1)")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(Color.black.opacity(checked ? 0.72 : 0.56))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                                                )
                                        )
                                        .padding(5)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.commonPage(String(describing: index + 1)))
                            .accessibilityAddTraits(checked ? .isSelected : [])
                        }
                    }
                }
                .frame(maxHeight: 380)
                HStack(spacing: 10) {
                    FlatTextButton(text: L10n.commonCancel, fullWidth: true) {
                        showPagePicker = false
                    }
                    FlatTextButton(
                        text: "\(L10n.detailDownload) (\(pickerSelection.count)/\(pages.count))",
                        primary: true,
                        enabled: !pickerSelection.isEmpty && !saving,
                        fullWidth: true
                    ) {
                        let picked = pickerSelection.sorted()
                        showPagePicker = false
                        savePages(picked)
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: 420)
            .pexiovGlass(
                RoundedRectangle(cornerRadius: 28, style: .continuous),
                tint: Color.black.opacity(0.34)
            )
            .shadow(color: Color.black.opacity(0.42), radius: 28, x: 0, y: 14)
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
    }

    private func savePages(_ indices: [Int]) {
        if saving || indices.isEmpty { return }
        saving = true
        saveState = nil
        let snapshot = pages
        Task {
            var ok = 0
            for (step, index) in indices.enumerated() {
                saveState = L10n.detailSaving(String(describing: step + 1), String(describing: indices.count))
                let base = illustId > 0 ? "pixiv_\(illustId)_p\(index)" : "pixiv_p\(index)"
                let url = snapshot.indices.contains(index) ? snapshot[index] : ""
                let result = await ImageSaver.saveOriginal(
                    candidates: PixivOriginal.candidates(url, index: index),
                    fileNameBase: base
                )
                if case .success = result { ok += 1 }
            }
            saveState = L10n.commonSavedOfToPhotos(String(describing: ok), String(describing: indices.count))
            saving = false
        }
    }
}

private struct MangaPlanBox {
    let plan: MangaPlan?
}

private struct MangaCacheKey: Hashable {
    let illustId: Int64
    let pages: [String]
    let language: String
    let rules: String
    let isManga: Bool
}

private struct MangaAutoKey: Hashable {
    let show: Bool
    let current: Int
    let cacheReady: Bool
    let available: Bool
    let translating: Bool
    let paused: Bool
    let ready: Bool
    let profile: String
    let linePresent: Bool
    let issue: String?
    let pageCount: Int
}

/// 漫画页：加载原图并按气泡译文嵌字；排版结果（含漏字/跳过信息）回传给工具栏。
@MainActor
private struct MangaPageImageView: View {
    let url: String
    let maxPixel: Int
    let lettering: String
    let onMissed: (MangaPlan?) -> Void

    @State private var rendered: UIImage?

    var body: some View {
        ZStack {
            if let rendered {
                Image(uiImage: rendered)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                RemoteImage(url: url, contentMode: .fit, maxPixel: maxPixel) {
                    Color.black
                }
            }
        }
        .task(id: lettering) {
            await render()
        }
    }

    private func render() async {
        rendered = nil
        let loaded = await ImageLoader.shared.image(for: url)
        guard !Task.isCancelled else { return }
        guard let image = loaded?.value else {
            onMissed(nil)
            return
        }
        let sendable = SendableImage(value: image)
        let text = lettering
        let result = await Task.detached(priority: .userInitiated) { () -> MangaRenderer.RenderResult? in
            MangaRenderer.typeset(image: sendable.value, lettering: text)
        }.value
        guard !Task.isCancelled else { return }
        if let result {
            rendered = result.image
            onMissed(result.plan)
        } else {
            rendered = nil
            onMissed(nil)
        }
    }
}

/// 单页缩放视图：每页独立缩放；双击 1x ↔ 2.5x、捏合 1x–6x、放大后拖动平移并夹在页面边界内。
@MainActor
private struct ZoomablePage: View {
    let url: String
    let pageMaxPixel: Int
    let lettering: String?
    let width: CGFloat
    let height: CGFloat
    let onMissed: (MangaPlan?) -> Void
    let onRatio: (CGFloat) -> Void
    let onZoomChange: (Bool) -> Void
    let onToggleChrome: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var startScale: CGFloat?
    @State private var dragBase: CGSize = .zero
    @State private var reportedZoom = false
    @State private var reportedRatio = false
    @State private var fittedSize: CGSize = .zero

    private func fitSize(for imageSize: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0, width > 0, height > 0 else { return .zero }
        let scale = min(width / imageSize.width, height / imageSize.height)
        return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    /// 按 `.fit` 实际绘制矩形限制平移范围，避免把上下/左右留白也当成可拖区域。
    private func clampedOffset(_ value: CGSize, scale: CGFloat) -> CGSize {
        let baseWidth = fittedSize.width > 0 ? fittedSize.width : width
        let baseHeight = fittedSize.height > 0 ? fittedSize.height : height
        let maxX = max(0, (baseWidth * scale - width) / 2)
        let maxY = max(0, (baseHeight * scale - height) / 2)
        return CGSize(
            width: min(max(value.width, -maxX), maxX),
            height: min(max(value.height, -maxY), maxY)
        )
    }

    var body: some View {
        ZStack {
            Group {
                if let lettering {
                    MangaPageImageView(url: url, maxPixel: pageMaxPixel, lettering: lettering, onMissed: onMissed)
                } else {
                    RemoteImage(url: url, contentMode: .fit, maxPixel: pageMaxPixel) {
                        Color.black
                    }
                }
            }
            .frame(width: width, height: height)
            .scaleEffect(scale)
            .offset(offset)
        }
        .frame(width: width, height: height)
        .clipped()
        .contentShape(Rectangle())
        .task(id: url) {
            guard !reportedRatio else { return }
            guard let image = await ImageLoader.shared.image(for: url, maxPixel: pageMaxPixel)?.value else { return }
            guard !Task.isCancelled, image.size.height > 0 else { return }
            let imageRatio = image.size.width / image.size.height
            fittedSize = fitSize(for: image.size)
            reportedRatio = true
            onRatio(imageRatio)
        }
        .onChange(of: url) { _, _ in
            reportedRatio = false
            fittedSize = .zero
            if reportedZoom {
                reportedZoom = false
                onZoomChange(false)
            }
            scale = 1
            offset = .zero
            dragBase = .zero
        }
        .gesture(
            MagnifyGesture()
                .onChanged { value in
                    if startScale == nil { startScale = scale }
                    let next = min(max((startScale ?? 1) * value.magnification, 1), 6)
                    scale = next
                    offset = clampedOffset(offset, scale: next)
                }
                .onEnded { _ in
                    startScale = nil
                    if scale <= 1.01 {
                        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.8)) {
                            scale = 1
                            offset = .zero
                        }
                        dragBase = .zero
                    } else {
                        offset = clampedOffset(offset, scale: scale)
                        dragBase = offset
                    }
                }
        )
        // 仅在放大时挂载拖动平移手势；1x 时完全不安装，避免与 ScrollView 的横向分页抢手势。
        .simultaneousGesture(
            scale > 1.01
                ? DragGesture()
                    .onChanged { value in
                        offset = clampedOffset(
                            CGSize(
                                width: dragBase.width + value.translation.width,
                                height: dragBase.height + value.translation.height
                            ),
                            scale: scale
                        )
                    }
                    .onEnded { _ in
                        offset = clampedOffset(offset, scale: scale)
                        dragBase = offset
                    }
                : nil
        )
        .onTapGesture(count: 2) {
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.8)) {
                if scale > 1.01 {
                    scale = 1
                    offset = .zero
                    dragBase = .zero
                } else {
                    scale = 2.5
                    offset = .zero
                    dragBase = .zero
                }
            }
        }
        .onTapGesture(count: 1) {
            onToggleChrome()
        }
        .onChange(of: scale) { _, newScale in
            let zoomed = newScale > 1.01
            if zoomed != reportedZoom {
                reportedZoom = zoomed
                onZoomChange(zoomed)
            }
            if newScale <= 1.01 {
                dragBase = .zero
                if offset != .zero { offset = .zero }
            } else {
                offset = clampedOffset(offset, scale: newScale)
                dragBase = offset
            }
        }
    }
}

/// 黑色半透明圆形图标按钮（全屏看图顶栏用）。
@MainActor
private struct RoundIconButton: View {
    let systemName: String
    let label: String
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.black.opacity(0.42)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
