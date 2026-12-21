import SwiftUI
import UIKit
import PexiovCore

/// 全屏看图 / 漫画阅读（对应原版 `ImageViewerScreen.kt`）：
/// - 侧翻：左右翻页（单指横滑且未放大时交给 ScrollView paging）；双击 1x ↔ 2.5x，捏合 1x–6x，放大后拖动平移。
/// - 竖读：纵向连续滚动，一屏接一屏往下看（单页强制横向居中）。
/// 顶栏：关闭 / 保存（当前页、全部）/ 方向切换 / 缩略图条；底部页码角标。
@MainActor
struct ImageViewerScreen: View {
    let urls: [String]
    var startIndex: Int = 0
    var aspectRatio: CGFloat = 0
    var thumbs: [String] = []
    var illustId: Int64 = 0
    var zoomSourceID: String? = nil
    var isManga: Bool = false

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovTransitionNamespace) private var zoomNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var ai = AiSettings.shared

    @State private var chromeVisible = true
    @State private var showThumbs = false
    @State private var saving = false
    @State private var saveState: String?
    @State private var scrollID: Int?
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var translatedPages: [Int: UIImage] = [:]
    @State private var translatingPages: Set<Int> = []
    @State private var mangaErrors: [Int: String] = [:]
    @State private var showTranslated = false
    @State private var translateAllTask: Task<Void, Never>?
    @State private var showMangaAlert = false
    @State private var mangaAlertText = ""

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

    private var pageRatio: CGFloat {
        aspectRatio > 0.05 ? aspectRatio : 0.7
    }

    private var clampedStart: Int {
        min(max(startIndex, 0), max(pages.count - 1, 0))
    }

    private var currentPage: Int {
        let raw = scrollID ?? clampedStart
        return min(max(raw, 0), max(pages.count - 1, 0))
    }

    init(
        urls: [String],
        startIndex: Int = 0,
        aspectRatio: CGFloat = 0,
        thumbs: [String] = [],
        illustId: Int64 = 0,
        zoomSourceID: String? = nil,
        isManga: Bool = false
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
    }

    var body: some View {
        GeometryReader { geo in
            let pageW = geo.size.width
            let pageH = geo.size.height
            ZStack {
                Color.black.ignoresSafeArea()

                if vertical {
                    verticalReader(pageW: pageW)
                } else {
                    horizontalReader(pageW: pageW, pageH: pageH)
                }

                // 顶栏
                if chromeVisible {
                    topChrome
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, metrics.safeTop)
                        .transition(.opacity)
                }

                // 缩略图条
                if showThumbs && pages.count > 1 {
                    thumbnailStrip
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, metrics.safeBottom)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // 底部状态：保存进度优先，其次页码 + 方向
                if let bottomText, chromeVisible || saveState != nil {
                    Text(bottomText)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.black.opacity(0.42)))
                        .padding(.bottom, (showThumbs ? 86 : 24) + metrics.safeBottom)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .allowsHitTesting(false)
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.25), value: chromeVisible)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.25), value: showThumbs)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .background(Color.black.ignoresSafeArea())
        .onChange(of: scrollID) { oldValue, newValue in
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.2)) {
                scale = 1
                offset = .zero
            }
            // 横向翻页落定给一次轻触感；竖读连续滚动不触发。
            if !vertical, let oldValue, let newValue, oldValue != newValue {
                Haptics.shared.select()
            }
        }
        .onChange(of: settings.readMode) { _, _ in
            scale = 1
            offset = .zero
        }
        .onDisappear {
            translateAllTask?.cancel()
        }
        .zoomNavigationTransition(sourceID: zoomSourceID, namespace: zoomNamespace)
        .alert(mangaAlertText, isPresented: $showMangaAlert) {
            Button(I18n.t("去配置")) {
                showMangaAlert = false
                router.push(.aiSettings)
            }
            Button(I18n.t("取消"), role: .cancel) {}
        }
    }

    private var bottomText: String? {
        if let saveState { return saveState }
        var parts: [String] = []
        if pages.count > 1 {
            parts.append("\(currentPage + 1) / \(pages.count)" + (vertical ? I18n.t(" · 竖读") : I18n.t(" · 左右翻页")))
        }
        if let mangaStatus {
            parts.append(mangaStatus)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var mangaStatus: String? {
        guard isManga else { return nil }
        if translatingPages.contains(currentPage) { return I18n.t("翻译中…") }
        if let error = mangaErrors[currentPage] { return I18n.f("翻译失败：{0}", String(describing: error)) }
        if showTranslated {
            return translatedPages[currentPage] != nil ? I18n.t("嵌字") : I18n.t("尚未翻译")
        }
        return nil
    }

    // MARK: - 阅读器

    @ViewBuilder
    private func horizontalReader(pageW: CGFloat, pageH: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(pages.indices, id: \.self) { index in
                    ZoomablePage(
                        url: pages[index],
                        translatedImage: showTranslated ? translatedPages[index] : nil,
                        width: pageW,
                        height: pageH,
                        scale: $scale,
                        offset: $offset,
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
        .scrollDisabled(scale > 1.01)
    }

    @ViewBuilder
    private func verticalReader(pageW: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 0) {
                ForEach(pages.indices, id: \.self) { index in
                    Group {
                        if showTranslated, let translated = translatedPages[index] {
                            Image(uiImage: translated)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        } else {
                            RemoteImage(url: pages[index], contentMode: .fit) {
                                Color.black
                            }
                        }
                    }
                    .frame(width: pageW, height: pageW / pageRatio)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        toggleChrome()
                    }
                    .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $scrollID)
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

    // MARK: - 顶栏 / 缩略图条

    private var topChrome: some View {
        HStack(spacing: 8) {
            RoundIconButton(systemName: "xmark", label: I18n.t("关闭")) {
                router.pop()
            }
            Spacer()
            Menu {
                Button(I18n.f("保存当前页（第 {0} 页）", String(describing: currentPage + 1))) {
                    savePages([currentPage])
                }
                if pages.count > 1 {
                    Button(I18n.f("保存全部（{0} 页）", String(describing: pages.count))) {
                        savePages(Array(pages.indices))
                    }
                }
            } label: {
                roundIconLabel(systemName: "arrow.down.to.line")
            }
            .accessibilityLabel(I18n.t("保存"))

            if isManga {
                Menu {
                    Button(showTranslated ? I18n.t("查看原图") : I18n.t("查看嵌字")) {
                        showTranslated.toggle()
                        if showTranslated, translatedPages[currentPage] == nil {
                            translatePage(currentPage)
                        }
                    }
                    Button(translatedPages[currentPage] == nil ? I18n.t("翻译当前页") : I18n.t("重译当前页")) {
                        translatePage(currentPage, force: translatedPages[currentPage] != nil)
                    }
                    if pages.count > 1 {
                        Button(I18n.t("翻译全部页")) {
                            translateAllPages()
                        }
                    }
                } label: {
                    roundIconLabel(systemName: "character.book.closed")
                }
                .accessibilityLabel(I18n.t("漫画翻译"))
            }

            if pages.count > 1 {
                RoundIconButton(
                    systemName: vertical ? "arrow.left.arrow.right" : "arrow.up.arrow.down",
                    label: vertical ? I18n.t("切换为侧翻") : I18n.t("切换为竖读")
                ) {
                    settings.updateReadMode(vertical ? 0 : 1)
                }
                RoundIconButton(
                    systemName: "square.grid.2x2",
                    label: showThumbs ? I18n.t("收起缩略图") : I18n.t("展开缩略图")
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
                        RemoteImage(url: thumbsResolved[index], contentMode: .fill) {
                            Color.black.opacity(0.4)
                        }
                        .frame(width: 44, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color.white, lineWidth: selected ? 2 : 0)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(I18n.f("第 {0} 页", String(describing: index + 1)))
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

    private func translatePage(_ index: Int, force: Bool = false) {
        guard isManga else { return }
        guard ai.isReady else {
            mangaAlertText = I18n.t("先启用翻译并配置当前引擎喵")
            showMangaAlert = true
            return
        }
        Task {
            await performTranslation(index, force: force)
        }
    }

    private func translateAllPages() {
        guard isManga else { return }
        guard ai.isReady else {
            mangaAlertText = I18n.t("先启用翻译并配置当前引擎喵")
            showMangaAlert = true
            return
        }
        translateAllTask?.cancel()
        translateAllTask = Task {
            for index in pages.indices {
                if Task.isCancelled { break }
                await performTranslation(index, force: translatedPages[index] != nil)
            }
        }
    }

    private func performTranslation(_ index: Int, force: Bool) async {
        guard urls.indices.contains(index), !translatingPages.contains(index) else { return }
        translatingPages.insert(index)
        mangaErrors.removeValue(forKey: index)
        let result = await MangaTranslator.shared.translatePage(
            url: urls[index],
            illustId: illustId,
            pageIndex: index,
            force: force
        )
        switch result {
        case .failure(let failure):
            mangaErrors[index] = failure.message
        case .success(let page):
            if let image = UIImage(data: page.imageData),
               let rendered = MangaRenderer.render(image: image, bubbles: page.bubbles) {
                translatedPages[index] = rendered
                showTranslated = true
            } else {
                mangaErrors[index] = I18n.t("嵌字失败，已保留原图")
            }
        }
        translatingPages.remove(index)
    }

    // MARK: - 保存

    private func savePages(_ indices: [Int]) {
        if saving || indices.isEmpty { return }
        saving = true
        saveState = nil
        let snapshot = pages
        Task {
            var ok = 0
            for (step, index) in indices.enumerated() {
                saveState = I18n.f("保存中 {0} / {1}", String(describing: step + 1), String(describing: indices.count))
                let base = illustId > 0 ? "pixiv_\(illustId)_p\(index)" : "pixiv_p\(index)"
                let url = snapshot.indices.contains(index) ? snapshot[index] : ""
                let result = await ImageSaver.saveOriginal(
                    candidates: PixivOriginal.candidates(url, index: index),
                    fileNameBase: base
                )
                if case .success = result { ok += 1 }
            }
            saveState = I18n.f("已保存 {0} / {1} 到相册", String(describing: ok), String(describing: indices.count))
            saving = false
        }
    }
}

/// 单页缩放视图：双击 1x ↔ 2.5x、捏合 1x–6x、放大后拖动平移、单击切换顶栏。
@MainActor
private struct ZoomablePage: View {
    let url: String
    let translatedImage: UIImage?
    let width: CGFloat
    let height: CGFloat
    @Binding var scale: CGFloat
    @Binding var offset: CGSize
    let onToggleChrome: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startScale: CGFloat?
    @State private var dragBase: CGSize = .zero

    var body: some View {
        Group {
            if let translatedImage {
                Image(uiImage: translatedImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                RemoteImage(url: url, contentMode: .fit) {
                    Color.black
                }
            }
        }
        .frame(width: width, height: height)
        .scaleEffect(scale)
        .offset(offset)
        .contentShape(Rectangle())
        .gesture(
            MagnifyGesture()
                .onChanged { value in
                    if startScale == nil { startScale = scale }
                    scale = min(max((startScale ?? 1) * value.magnification, 1), 6)
                }
                .onEnded { _ in
                    startScale = nil
                    if scale <= 1.01 {
                        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.8)) {
                            scale = 1
                            offset = .zero
                        }
                    }
                }
        )
        .simultaneousGesture(
            DragGesture()
                .onChanged { value in
                    guard scale > 1.01 else { return }
                    offset = CGSize(
                        width: dragBase.width + value.translation.width,
                        height: dragBase.height + value.translation.height
                    )
                }
                .onEnded { _ in
                    if scale > 1.01 {
                        dragBase = offset
                    } else {
                        dragBase = .zero
                        offset = .zero
                    }
                }
        )
        .onTapGesture(count: 2) {
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.8)) {
                if scale > 1.01 {
                    scale = 1
                    offset = .zero
                    dragBase = .zero
                } else {
                    scale = 2.5
                }
            }
        }
        .onTapGesture(count: 1) {
            onToggleChrome()
        }
        .onChange(of: scale) { _, newScale in
            if newScale <= 1.01 {
                dragBase = .zero
                if offset != .zero { offset = .zero }
            }
        }
    }
}

/// 黑色半透明圆形图标按钮（全屏看图顶栏用）。
@MainActor
private struct RoundIconButton: View {
    let systemName: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.black.opacity(0.42)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
