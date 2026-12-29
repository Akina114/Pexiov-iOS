import SwiftUI
import UIKit
import PexiovCore

/// 作品详情页（对应原版 `DetailScreen.kt`）：
/// 渐进模糊 + 折叠大标题顶栏（返回 / 收藏菜单 / 星标直切）、主图 + 多页缩略条、
/// 数据卡（浏览 / 收藏 / 点赞 + 类型 · 比例 · 时间 · 分级 · AI）、标题 · 作者 · 标签 · PID · 简介、
/// 系列连读、开始阅读、作者的其他作品、相关推荐；
/// 底部常驻操作栏：下载 / 浏览器打开 / 分享 + 主按钮（查看大图 / 查看封面 ↔ 回到顶部）。
@MainActor
struct DetailScreen: View {
    let illust: Illust
    /// 从卡片点击进来时的 zoom 来源 ID（iOS 18+ 原生 zoom 转场用）。
    let zoomSourceID: String?
    /// 私密收藏等入口进入时不写入浏览历史。
    let recordHistory: Bool

    @EnvironmentObject private var router: AppRouter
    @Environment(\.openURL) private var openURL
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @Environment(\.pexiovTransitionNamespace) private var zoomNamespace
    @Environment(\.displayScale) private var displayScale
    @ObservedObject private var favorites = FavoritesStore.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var downloadQueue = DownloadQueue.shared

    @State private var detail: Illust
    @State private var pageIndex = 0
    @State private var related: [Illust] = []
    @State private var relatedQueue: [Int64] = []
    @State private var relatedExpanded: Set<Int64> = []
    @State private var relatedLoading = false
    @State private var relatedFailed = false
    @State private var relatedLoadMoreFailed = false
    @State private var relatedEndReached = false
    @State private var authorWorks: [Illust] = []
    @State private var scrollOffset: CGFloat = 0
    @State private var saving = false
    @State private var saveResult: String?
    @State private var gifSaving = false
    @State private var relatedTask: Task<Void, Never>?
    @State private var gifTask: Task<Void, Never>?
    @State private var seriesOpeningId: Int64 = 0
    @State private var seriesProblem: String?
    @State private var showDownloadDialog = false
    @StateObject private var toast = ToastPresenter()

    private let repository = PixivRepository.shared

    init(illust: Illust, zoomSourceID: String? = nil, recordHistory: Bool = true) {
        self.illust = illust
        self.zoomSourceID = zoomSourceID
        self.recordHistory = recordHistory
        _detail = State(initialValue: illust)
    }

    // MARK: - 派生状态

    private var starred: Bool {
        favorites.contains(illust.id)
    }

    private var barTitle: String {
        shortenForTopBar(detail.title.isEmpty ? L10n.detailArtwork : detail.title)
    }

    private var isMuted: Bool {
        mutes.hidden(id: detail.id, userId: detail.userId, tags: detail.tags)
    }

    private var isScrolled: Bool {
        scrollOffset > 240
    }

    private var currentPage: Int {
        min(max(pageIndex, 0), max(detail.pageCount - 1, 0))
    }

    private var mainRatio: CGFloat {
        if detail.width > 0 && detail.height > 0 {
            return CGFloat(detail.width) / CGFloat(detail.height)
        }
        return 0.7
    }

    private var worksUrl: String {
        PixivUrls.artworkPage(detail.id)
    }

    /// 分享文案：标题 + 画师 + PID + 链接（对齐 pixiv 官方客户端口径）。
    private var shareText: String {
        var lines: [String] = []
        let title = detail.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { lines.append(title) }
        let artist = detail.userName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !artist.isEmpty {
            var line = L10n.detailArtist(artist)
            if detail.userId > 0 { line += L10n.detailUid(detail.userId) }
            lines.append(line)
        }
        lines.append(L10n.detailPid(detail.id))
        lines.append(worksUrl)
        return lines.joined(separator: "\n")
    }

    /// 数据卡第二行：类型 · 尺寸 · 发布时间 · 分级 · AI 生成。
    private var metaLine: String {
        var parts: [String] = [detail.typeLabel, "\(detail.width)×\(detail.height)"]
        if !detail.createDateLabel.isEmpty { parts.append(detail.createDateLabel) }
        if let rating = detail.ratingLabel { parts.append(rating) }
        if detail.aiType == 2 { parts.append(L10n.detailAiGenerated) }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var introText: String {
        stripHTML(detail.comment)
    }

    private var saveAllLabel: String {
        if saving {
            return saveResult ?? L10n.detailSaving2
        }
        if detail.isUgoira {
            return L10n.detailSaveCover
        }
        if detail.pageCount > 1 {
            return L10n.detailSaveAllPages(detail.pageCount)
        }
        return L10n.detailSaveOriginalToPhotos
    }

    private var shownRelated: [Illust] {
        ContentFilter.visible(related)
    }

    private var shownAuthorWorks: [Illust] {
        var seen = Set<Int64>()
        return ContentFilter.visible(authorWorks).filter { work in
            guard work.id != detail.id else { return false }
            return seen.insert(work.id).inserted
        }
    }

    /// 当前作品命中的本机屏蔽项（用于占位页逐条解除）。
    private var mutedEntries: [MuteEntry] {
        var list: [MuteEntry] = []
        if let entry = MuteEntry.work(id: detail.id, title: detail.title), mutes.contains(entry) {
            list.append(entry)
        }
        if let entry = MuteEntry.user(id: detail.userId, name: detail.userName), mutes.contains(entry) {
            list.append(entry)
        }
        for tag in detail.tags {
            if let entry = MuteEntry.tag(name: tag), mutes.contains(entry) {
                list.append(entry)
            }
        }
        return list
    }

    // MARK: - 页面

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            if isMuted {
                mutedPlaceholder
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 12) {
                            ScrollOffsetReporter()

                            mainImage

                            if detail.pageCount > 1 {
                                thumbnailStrip
                            }

                            statsCard

                            infoCard

                            if detail.seriesId > 0 {
                                seriesCard
                            }

                            if detail.pageCount > 1 {
                                FlatTextButton(
                                    text: L10n.detailStartReadingPages(detail.pageCount),
                                    primary: true,
                                    fullWidth: true
                                ) {
                                    openViewer(at: pageIndex)
                                }
                            }

                            saveButtons

                            if !shownAuthorWorks.isEmpty {
                                authorWorksSection
                            }

                            InlineCommentsView(
                                novel: false,
                                workId: detail.id,
                                workTitle: detail.title
                            )

                            if !shownRelated.isEmpty || relatedLoading || relatedFailed {
                                relatedSection
                            }

                            Spacer().frame(height: 16)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: true, hasOverlayBar: true))
                        .padding(.bottom, 84)
                        .id("detail-top")
                    }
                    .trackScrollOffset { scrollOffset = $0 }
                    .overlay(alignment: .bottom) {
                        bottomBar(proxy: proxy)
                    }
                }
            }

            DetailTopBar(
                title: barTitle,
                showLargeTitle: !isMuted,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: isMuted ? nil : AnyView(topTrailing)
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .modifier(ToastOverlay(presenter: toast))
        .task(id: illust.id) {
            if recordHistory {
                FeatureLogRecorder.shared.record("查看作品", detail: "id=\(illust.id)")
            }
            if recordHistory, !mutes.hidden(id: illust.id, userId: illust.userId, tags: illust.tags) {
                HistoryStore.shared.record(
                    kind: .artwork,
                    id: String(illust.id),
                    title: illust.title,
                    cover: illust.thumbUrl,
                    authorId: illust.userId,
                    tags: illust.tags
                )
            }
            if let loaded = await repository.illustDetail(id: illust.id) {
                var updated = illust
                updated.pageCount = max(max(loaded.pageCount, 1), illust.pageCount)
                updated.pageCount = max(updated.pageCount, 1)
                updated.type = loaded.type != 0 ? loaded.type : illust.type
                updated.width = loaded.width > 0 ? loaded.width : illust.width
                updated.height = loaded.height > 0 ? loaded.height : illust.height
                updated.thumbUrl = loaded.thumbUrl.contains("_p0_") || illust.thumbUrl.isEmpty
                    ? loaded.thumbUrl
                    : illust.thumbUrl
                updated.viewCount = loaded.viewCount > 0 ? loaded.viewCount : illust.viewCount
                updated.bookmarkCount = loaded.bookmarkCount > 0 ? loaded.bookmarkCount : illust.bookmarkCount
                updated.likeCount = loaded.likeCount
                updated.createDate = loaded.createDate.isEmpty ? illust.createDate : loaded.createDate
                updated.comment = loaded.comment.isEmpty ? illust.comment : loaded.comment
                updated.xRestrict = loaded.xRestrict > 0 ? loaded.xRestrict : illust.xRestrict
                updated.aiType = loaded.aiType != 0 ? loaded.aiType : illust.aiType
                updated.title = loaded.title.isEmpty ? illust.title : loaded.title
                updated.userName = loaded.userName.isEmpty ? illust.userName : loaded.userName
                updated.userId = loaded.userId > 0 ? loaded.userId : illust.userId
                updated.tags = loaded.tags.isEmpty ? illust.tags : loaded.tags
                updated.tagTranslations = loaded.tagTranslations.isEmpty ? illust.tagTranslations : loaded.tagTranslations
                updated.seriesId = loaded.seriesId > 0 ? loaded.seriesId : illust.seriesId
                updated.seriesTitle = loaded.seriesTitle.isEmpty ? illust.seriesTitle : loaded.seriesTitle
                updated.seriesOrder = loaded.seriesOrder > 0 ? loaded.seriesOrder : illust.seriesOrder
                updated.seriesPrevId = loaded.seriesPrevId > 0 ? loaded.seriesPrevId : illust.seriesPrevId
                updated.seriesNextId = loaded.seriesNextId > 0 ? loaded.seriesNextId : illust.seriesNextId
                detail = updated
                favorites.update(updated)
            }
            if recordHistory, detail.seriesId > 0, !isMuted {
                SeriesStore.shared.markRead(
                    ref: SeriesRef(id: detail.seriesId, title: detail.seriesTitle, novel: false),
                    workId: detail.id
                )
            }
        }
        .task(id: illust.id) {
            startInitialRelated(id: illust.id)
        }
        .task(id: "\(illust.id)-\(detail.userId)") {
            let userId = detail.userId
            guard userId > 0 else {
                authorWorks = []
                return
            }
            let list = await repository.userWorks(userId: userId, excludeId: illust.id, limit: 10)
            guard !Task.isCancelled, detail.userId == userId else { return }
            let author = detail.userName
            let filled = list.map { work -> Illust in
                guard work.userName.isEmpty, !author.isEmpty else { return work }
                var copy = work
                copy.userName = author
                return copy
            }
            withAnimation(.easeOut(duration: 0.2)) {
                authorWorks = filled
            }
        }
        .environment(\.pexiovZoomContext, ZoomContext.related(illust.id))
        .zoomNavigationTransition(sourceID: zoomSourceID, namespace: zoomNamespace)
        .overlay {
            if showDownloadDialog {
                downloadDialog
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showDownloadDialog)
        .onChange(of: illust.id) { _, _ in
            relatedTask?.cancel()
            relatedTask = nil
            gifTask?.cancel()
            gifTask = nil
            gifSaving = false
        }
        .onDisappear {
            relatedTask?.cancel()
            relatedTask = nil
            gifTask?.cancel()
            gifTask = nil
        }
    }

    // MARK: - 顶栏 / 底栏

    private var topTrailing: some View {
        HStack(spacing: 8) {
            GlassIconButton(systemName: "magnifyingglass", label: L10n.commonSearch) {
                Haptics.shared.impact(.light)
                router.push(.search)
            }
            Menu {
                Button {
                    favorites.edit(detail)
                } label: {
                    Label(L10n.detailBookmarkTags, systemImage: "heart.text.square")
                }
                Divider()
                Button {
                    if let entry = MuteEntry.work(id: detail.id, title: detail.title) {
                        mute(entry, leave: true)
                    }
                } label: {
                    Label(L10n.detailMuteThisArtwork, systemImage: "eye.slash")
                }
                if let entry = MuteEntry.user(id: detail.userId, name: detail.userName) {
                    Button {
                        mute(entry, leave: false)
                    } label: {
                        Label(L10n.commonMuteArtist, systemImage: "person.crop.circle.badge.xmark")
                    }
                }
                if !detail.tags.isEmpty {
                    Divider()
                    ForEach(detail.tags, id: \.self) { tag in
                        Button {
                            if let entry = MuteEntry.tag(name: tag) {
                                mute(entry, leave: false)
                            }
                        } label: {
                            Text(L10n.detailMuteTag(String(describing: tag)))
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
            GlassIconButton(
                systemName: starred ? "heart.fill" : "heart",
                label: starred ? L10n.commonRemoveFromLocalFavorites : L10n.commonAddToLocalFavorites,
                onLongPress: { favorites.edit(detail) }
            ) {
                toggleStar()
            }
        }
    }

    private func bottomBar(proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 10) {
            GlassIconButton(systemName: "arrow.down.to.line", label: L10n.detailDownload) {
                showDownloadDialog = true
            }
            GlassIconButton(systemName: "safari", label: L10n.commonOpenInBrowser) {
                if let url = URL(string: worksUrl) {
                    WebBrowserPolicy.openExternal(url)
                }
            }
            ShareLink(item: shareText) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 40, height: 40)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .pexiovGlass(Circle())
            .accessibilityLabel(L10n.commonShare)
            FlatTextButton(
                text: isScrolled ? L10n.detailBackToTop : (detail.isUgoira ? L10n.detailViewCover : L10n.detailViewFullImage),
                primary: true,
                fullWidth: true
            ) {
                if isScrolled {
                    withAnimation(.easeInOut(duration: 0.28)) {
                        proxy.scrollTo("detail-top", anchor: .top)
                    }
                } else {
                    openViewer(at: detail.isUgoira ? 0 : pageIndex)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(
            LinearGradient(
                colors: [
                    colors.pageBackground.opacity(0),
                    colors.pageBackground.opacity(0.94),
                    colors.pageBackground,
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        )
    }

    // MARK: - 被屏蔽占位

    private var mutedPlaceholder: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            Image(systemName: "eye.slash")
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(colors.onSurfaceVariant)
            Text(L10n.detailThisWorkIsMuted)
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
                                FlatTextButton(text: L10n.commonUnmute) {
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
            FlatTextButton(text: L10n.commonBack, primary: true) {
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

    // MARK: - 下载弹窗

    private var downloadDialog: some View {
        let total = max(detail.pageCount, 1)
        let current = currentPage
        return OverlayDialog(
            title: L10n.detailDownloadToApp,
            summary: detail.isUgoira
                ? L10n.detailUgoiraCanBeSavedAs
                : (detail.title.isEmpty ? "PID \(detail.id)" : detail.title)
        ) {
            VStack(spacing: 8) {
                if detail.isUgoira {
                    FlatTextButton(
                        text: gifSaving ? L10n.detailGeneratingGif : L10n.detailSaveAnimatedGif,
                        primary: true,
                        enabled: !gifSaving,
                        fullWidth: true
                    ) {
                        saveUgoiraGif()
                    }
                    FlatTextButton(text: L10n.detailSaveCover, fullWidth: true) {
                        enqueueDownload(indices: [current])
                    }
                } else {
                    FlatTextButton(
                        text: total > 1
                            ? L10n.detailDownloadCurrentPage(String(describing: current + 1), String(describing: total))
                            : L10n.detailDownloadOriginal,
                        primary: true,
                        fullWidth: true
                    ) {
                        enqueueDownload(indices: [current])
                    }
                }
                if total > 1 {
                    FlatTextButton(text: L10n.detailDownloadAllPages(total), fullWidth: true) {
                        enqueueDownload(indices: Array(0..<total))
                    }
                }
                HStack(spacing: 10) {
                    FlatTextButton(text: L10n.commonCancel, fullWidth: true) {
                        showDownloadDialog = false
                    }
                    FlatTextButton(text: L10n.commonDownloadQueue, fullWidth: true) {
                        showDownloadDialog = false
                        router.push(.downloads)
                    }
                }
            }
        }
    }

    private func enqueueDownload(indices: [Int]) {
        let added = downloadQueue.enqueue(illust: detail, indices: indices)
        showDownloadDialog = false
        if downloadQueue.errorMessage != nil {
            saveResult = L10n.detailDownloadHistoryErrorRetryFrom
        } else if added == 0 {
            saveResult = L10n.detailSelectedPagesAreAlreadyIn
        } else if downloadQueue.state.paused {
            saveResult = L10n.detailAddedToDownloadQueuePages2(added)
        } else {
            saveResult = L10n.detailAddedToDownloadQueuePages(added)
        }
    }

    // MARK: - 主图 / 缩略条

    @ViewBuilder
    private var mainImage: some View {
        ZStack(alignment: .bottomTrailing) {
            if detail.isUgoira {
                UgoiraPlayerView(illust: detail)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(mainRatio, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else if detail.pageCount > 1 {
                Color.clear
                    .aspectRatio(mainRatio, contentMode: .fit)
                    .overlay {
                        GeometryReader { geo in
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 0) {
                                    ForEach(0..<detail.pageCount, id: \.self) { index in
                                        detailPageImage(index)
                                            .frame(width: geo.size.width, height: geo.size.height)
                                            .id(index)
                                            .zoomTransitionSource(
                                                id: index == currentPage
                                                    ? ZoomContext.viewerSourceID(illustId: detail.id)
                                                    : nil,
                                                namespace: zoomNamespace
                                            )
                                    }
                                }
                                .scrollTargetLayout()
                            }
                            .scrollTargetBehavior(.paging)
                            .scrollPosition(id: pageScrollSelection)
                        }
                    }
                    .background(colors.surfaceVariant)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                detailPageImage(pageIndex)
                    .aspectRatio(mainRatio, contentMode: .fit)
                    .zoomTransitionSource(
                        id: ZoomContext.viewerSourceID(illustId: detail.id),
                        namespace: zoomNamespace
                    )
            }
            if detail.pageCount > 1 {
                Text("\(currentPage + 1)/\(detail.pageCount)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.42)))
                    .padding(8)
            }
        }
    }

    private var pageScrollSelection: Binding<Int?> {
        Binding(
            get: { currentPage },
            set: { newValue in
                guard let newValue, newValue != pageIndex else { return }
                Haptics.shared.select()
                pageIndex = newValue
            }
        )
    }

    private func detailPageImage(_ index: Int) -> some View {
        RemoteImage(
            url: detail.pageUrl(index),
            contentMode: .fit,
            maxPixel: Int(max(1, metrics.contentWidth - 32) * displayScale)
        ) {
            colors.surfaceVariant
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surfaceVariant)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            openViewer(at: index)
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(L10n.detailViewFullImage)
    }

    @ViewBuilder
    private var thumbnailStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(0..<detail.pageCount, id: \.self) { index in
                    let selected = index == pageIndex
                    Button {
                        Haptics.shared.impact(.light)
                        pageIndex = index
                    } label: {
                        RemoteImage(
                            url: detail.pageUrl(index, thumb: true),
                            contentMode: .fill,
                            maxPixel: Int(64 * displayScale)
                        ) {
                            colors.surfaceVariant
                        }
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(colors.primary, lineWidth: selected ? 2 : 0)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.commonPage(String(describing: index + 1)))
                }
            }
        }
    }

    // MARK: - 数据卡 / 信息卡

    private var statsCard: some View {
        NexioCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 0) {
                    statPill(value: detail.viewCount, label: L10n.commonBrowse)
                    statPill(value: detail.bookmarkCount, label: L10n.commonBookmarks2)
                    if detail.likeCount > 0 {
                        statPill(value: detail.likeCount, label: L10n.detailLikes)
                    }
                }
                Text(metaLine)
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func statPill(value: Int, label: String) -> some View {
        VStack(spacing: 2) {
            Text(formatCount(value))
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(colors.onSurfaceVariant)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var infoCard: some View {
        NexioCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text(detail.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                AuthorRow(
                    userName: detail.userName,
                    userId: detail.userId,
                    meta: "",
                    onOpenUser: { router.push(.user($0)) }
                )
                if !detail.tags.isEmpty {
                    ChipFlowLayout(spacing: 8) {
                        ForEach(detail.tags, id: \.self) { tag in
                            TagChip(tag: tag, translation: detail.tagTranslations[tag] ?? "") {
                                openTag(tag)
                            }
                        }
                    }
                }
                Text("PID \(detail.id)")
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .contentShape(Rectangle())
                    .onTapGesture { copyPID() }
                    .onLongPressGesture(minimumDuration: 0.45) { copyPID() }
                if !introText.isEmpty {
                    Text(introText)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(6)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - 保存 / 系列 / 作者其他作品 / 相关推荐

    @ViewBuilder
    private var saveButtons: some View {
        VStack(spacing: 10) {
            FlatTextButton(
                text: saveAllLabel,
                primary: true,
                enabled: !saving,
                fullWidth: true
            ) {
                saveAllPages()
            }
            if detail.pageCount > 1 {
                FlatTextButton(
                    text: L10n.detailSaveThisPage(String(describing: currentPage + 1), String(describing: detail.pageCount)),
                    enabled: !saving,
                    fullWidth: true
                ) {
                    saveCurrentPage()
                }
            }
            if isMangaWork {
                FlatTextButton(text: L10n.detailMangaTranslation, enabled: !saving, fullWidth: true) {
                    openViewer(at: pageIndex, autoTranslate: true)
                }
            }
            if let saveResult {
                Text(saveResult)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var isMangaWork: Bool {
        detail.isManga || (!detail.isUgoira && MangaTags.anyManga(detail.tags))
    }

    @ViewBuilder
    private var seriesCard: some View {
        NexioCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text(detail.seriesLabel ?? L10n.commonSeries(String(describing: detail.seriesTitle.isEmpty ? L10n.commonSeries2 : detail.seriesTitle)))
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                FlatTextButton(text: L10n.detailChaptersAndTracking, primary: true, fullWidth: true) {
                    router.push(.series(SeriesRef(id: detail.seriesId, title: detail.seriesTitle, novel: false)))
                }
                if detail.seriesPrevId > 0 || detail.seriesNextId > 0 {
                    HStack(spacing: 12) {
                        FlatTextButton(
                            text: L10n.detailPreviousChapter,
                            enabled: detail.seriesPrevId > 0 && seriesOpeningId == 0,
                            fullWidth: true
                        ) {
                            openSeriesChapter(detail.seriesPrevId)
                        }
                        FlatTextButton(
                            text: L10n.detailNextChapter,
                            enabled: detail.seriesNextId > 0 && seriesOpeningId == 0,
                            fullWidth: true
                        ) {
                            openSeriesChapter(detail.seriesNextId)
                        }
                    }
                }
                let status: String? = seriesOpeningId > 0 ? L10n.commonLoading : seriesProblem
                if let status {
                    Text(status)
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            }
        }
    }

    private var authorWorksSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                SmallTitle(text: L10n.detailMoreFromThisArtist)
                Spacer(minLength: 0)
                FlatTextButton(text: L10n.detailAll) {
                    if detail.userId > 0 { router.push(.user(detail.userId)) }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(shownAuthorWorks) { work in
                        Button {
                            Haptics.shared.impact(.light)
                            router.pushDetail(work, sourceContext: ZoomContext.authorWorks(illust.id))
                        } label: {
                            RemoteImage(
                                url: work.coverUrl,
                                contentMode: .fill,
                                maxPixel: Int((96 / 0.72) * displayScale)
                            ) {
                                colors.surfaceVariant
                            }
                            .frame(width: 96, height: 96 / 0.72)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .zoomTransitionSource(
                            id: ZoomContext.sourceID(context: ZoomContext.authorWorks(illust.id), illustId: work.id),
                            namespace: zoomNamespace
                        )
                    }
                }
                .padding(.horizontal, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity)
    }

    @ViewBuilder
    private var relatedSection: some View {
        let columns = min(max(settings.gridColumns, 1), 5)
        VStack(alignment: .leading, spacing: 12) {
            SmallTitle(text: L10n.detailRelatedWorks)
                .padding(.top, 4)
            if shownRelated.isEmpty {
                if relatedLoading {
                    HStack {
                        Spacer(minLength: 0)
                        ProgressView()
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 12)
                } else if relatedFailed {
                    VStack(spacing: 8) {
                        Text(L10n.detailRelatedRecommendationsFailedToLoad)
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                        FlatTextButton(text: L10n.commonRetry) {
                            startInitialRelated(id: illust.id)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
            } else {
                if columns <= 1 {
                    ForEach(shownRelated) { item in
                        IllustCard(illust: item) {
                            router.pushDetail(item, sourceContext: ZoomContext.related(illust.id))
                        }
                    }
                } else {
                    // 多列：跟搜索页 / 排行页同一套瀑布流（IllustTile 卡片）
                    MasonryGrid(
                        items: shownRelated,
                        columns: columns,
                        availableWidth: max(1, metrics.contentWidth - 32),
                        spacing: 10,
                        rowScale: settings.gridRowScale
                    ) { item in
                        IllustTile(illust: item) {
                            router.pushDetail(item, sourceContext: ZoomContext.related(illust.id))
                        }
                    }
                }
                relatedFooter
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity)
    }

    @ViewBuilder
    private var relatedFooter: some View {
        if relatedLoading {
            HStack {
                Spacer(minLength: 0)
                ProgressView()
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10)
        } else if relatedLoadMoreFailed {
            HStack(spacing: 8) {
                Text(L10n.detailCouldNotLoadMoreRelated)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                FlatTextButton(text: L10n.commonRetry) {
                    startLoadMoreRelated()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        } else if !relatedEndReached {
            Color.clear
                .frame(height: 1)
                .onAppear {
                    startLoadMoreRelated()
                }
        }
    }

    private func fetchRelatedWithRetry(id: Int64) async -> [Illust]? {
        for attempt in 0..<2 {
            if Task.isCancelled { return nil }
            do {
                return try await repository.related(id: id)
            } catch is CancellationError {
                return nil
            } catch {
                if attempt == 0 {
                    try? await Task.sleep(for: .milliseconds(600))
                }
            }
        }
        return nil
    }

    private func startInitialRelated(id: Int64) {
        relatedTask?.cancel()
        relatedTask = Task { @MainActor in
            await loadInitialRelated(id: id)
            if !Task.isCancelled, self.illust.id == id {
                relatedTask = nil
            }
        }
    }

    private func startLoadMoreRelated() {
        guard relatedTask == nil else { return }
        let workId = illust.id
        relatedTask = Task { @MainActor in
            await loadMoreRelated()
            if !Task.isCancelled, self.illust.id == workId {
                relatedTask = nil
            }
        }
    }

    private func loadInitialRelated(id: Int64) async {
        let workId = illust.id
        related = []
        relatedQueue = []
        relatedExpanded = []
        relatedEndReached = false
        relatedFailed = false
        relatedLoadMoreFailed = false
        relatedLoading = true
        let list = await fetchRelatedWithRetry(id: id)
        guard !Task.isCancelled, illust.id == workId else { return }
        guard let list else {
            relatedLoading = false
            relatedFailed = true
            return
        }
        relatedExpanded.insert(id)
        let filtered = list.filter { $0.id != id }
        withAnimation(.easeOut(duration: 0.2)) {
            related = filtered
        }
        enqueueRelatedSources(filtered)
        if relatedQueue.isEmpty {
            relatedEndReached = true
        }
        relatedLoading = false
    }

    /// 把一批作品 id 排进「待扩展」队列，供上滑到底时继续拉相关推荐。
    private func enqueueRelatedSources(_ items: [Illust]) {
        var known = Set(relatedQueue)
        for item in items where item.id != illust.id && !relatedExpanded.contains(item.id) && !known.contains(item.id) {
            relatedQueue.append(item.id)
            known.insert(item.id)
        }
    }

    /// 滑到底部时继续扩展相关推荐：拿队列里的作品去拉它们的相关推荐，去重后追加（可一直往下翻）。
    private func loadMoreRelated() async {
        guard !relatedLoading, !relatedEndReached else { return }
        let workId = illust.id
        relatedLoading = true
        relatedLoadMoreFailed = false
        var added: [Illust] = []
        var seen = Set(related.map(\.id))
        seen.insert(illust.id)
        var attempts = 0
        while attempts < 3, let sourceId = relatedQueue.first {
            if relatedExpanded.contains(sourceId) {
                relatedQueue.removeFirst()
                continue
            }
            attempts += 1
            let list = await fetchRelatedWithRetry(id: sourceId)
            guard !Task.isCancelled, illust.id == workId else { return }
            guard let list else {
                // 失败时保留队首来源，稍后可重试；不提前判定到底。
                relatedLoadMoreFailed = true
                relatedLoading = false
                return
            }
            relatedQueue.removeFirst()
            relatedExpanded.insert(sourceId)
            var fresh: [Illust] = []
            for item in list where item.id != illust.id && seen.insert(item.id).inserted {
                if ContentFilter.visible(item) { fresh.append(item) }
            }
            added.append(contentsOf: fresh)
            enqueueRelatedSources(fresh)
        }
        if !added.isEmpty {
            withAnimation(.easeOut(duration: 0.2)) {
                related.append(contentsOf: added)
            }
        }
        if relatedQueue.isEmpty {
            relatedEndReached = true
        }
        relatedLoading = false
    }

    // MARK: - 动作

    private func openSeriesChapter(_ id: Int64) {
        guard id > 0, seriesOpeningId == 0 else { return }
        seriesOpeningId = id
        seriesProblem = nil
        Task {
            let work = await repository.illustDetail(id: id)
            seriesOpeningId = 0
            guard let work, work.id == id else {
                seriesProblem = L10n.detailCouldnTLoadTryAgain
                return
            }
            guard ContentFilter.visible(work) else {
                seriesProblem = L10n.detailThisChapterIsFilteredOr
                return
            }
            router.pushDetail(work)
        }
    }

    private func openTag(_ tag: String) {
        SearchSession.shared.pendingQuery = SearchQuery.tagToken(tag)
        SearchSession.shared.searchType = 0
        SettingsStore.shared.updateSearchSort(0)
        router.push(.search)
    }

    private func copyPID() {
        UIPasteboard.general.string = String(detail.id)
        Haptics.shared.impact(.light)
        toast.show(L10n.detailCopiedToClipboard)
    }

    private func mute(_ entry: MuteEntry, leave: Bool) {
        Haptics.shared.impact(.light)
        mutes.setMuted(entry, true)
        if leave {
            router.pop()
        } else {
            saveResult = L10n.detailMuted(String(describing: entry.label))
        }
    }

    private func toggleStar() {
        favorites.toggle(detail)
        Haptics.shared.impact(.light)
    }

    private func openViewer(at index: Int, autoTranslate: Bool = false) {
        let clamped = min(max(index, 0), max(detail.pageCount - 1, 0))
        let spec = ViewerSpec(
            urls: detail.pageUrls,
            startIndex: clamped,
            aspectRatio: detail.height > 0 ? CGFloat(detail.width) / CGFloat(detail.height) : 0,
            thumbs: detail.pageUrls.indices.map { detail.pageUrl($0, thumb: true) },
            illustId: detail.id,
            zoomSourceID: ZoomContext.viewerSourceID(illustId: detail.id),
            isManga: isMangaWork,
            autoTranslate: autoTranslate
        )
        router.push(.viewer(spec))
    }

    /// 动图保存 GIF：下载并解压帧，在后台编码后写入系统相册。
    private func saveUgoiraGif() {
        guard !gifSaving, detail.isUgoira else { return }
        gifSaving = true
        showDownloadDialog = false
        saveResult = L10n.detailGeneratingAnimatedGif
        let id = detail.id
        let title = detail.title
        let userName = detail.userName
        let renamed = settings.renameOnSave
        gifTask?.cancel()
        gifTask = Task { @MainActor in
            defer {
                if illust.id == id { gifSaving = false }
                if illust.id == id { gifTask = nil }
            }
            do {
                let loaded = try await UgoiraService.shared.load(illustId: id)
                guard !Task.isCancelled, illust.id == id else { return }
                let data = try await Task.detached(priority: .userInitiated) {
                    try GifEncoder.encode(loaded: loaded)
                }.value
                guard !Task.isCancelled, illust.id == id else { return }
                let base = SaveFileName.base(title: title, userName: userName, id: id, page: 0, renamed: renamed)
                let result = await ImageSaver.saveGIF(data: data, fileName: "\(base).gif")
                guard !Task.isCancelled, illust.id == id else { return }
                switch result {
                case .success:
                    saveResult = L10n.detailSavedAnimatedGifToGallery
                case .failure(let error):
                    saveResult = ErrorText.of(error)
                }
            } catch is CancellationError {
                if illust.id == id { saveResult = nil }
            } catch {
                guard !Task.isCancelled, illust.id == id else { return }
                saveResult = ErrorText.of(error)
            }
        }
    }

    private func saveAllPages() {
        if saving { return }
        saving = true
        saveResult = nil
        let multi = detail.pageCount > 1
        let total = multi ? detail.pageCount : 1
        let snapshot = detail
        let renamed = settings.renameOnSave
        Task {
            var ok = 0
            for index in 0..<total {
                saveResult = L10n.detailSaving(String(describing: index + 1), String(describing: total))
                let base = SaveFileName.base(
                    title: snapshot.title,
                    userName: snapshot.userName,
                    id: snapshot.id,
                    page: index,
                    renamed: renamed
                )
                let result = await ImageSaver.saveOriginal(
                    candidates: PixivOriginal.candidates(snapshot.pageUrl(index), index: index),
                    fileNameBase: base
                )
                if case .success = result { ok += 1 }
            }
            if ok == total {
                saveResult = L10n.detailSavedOriginalsToPhotos(ok)
            } else {
                saveResult = L10n.detailSavedOfOriginalsTheRest(String(describing: ok), String(describing: total))
            }
            saving = false
        }
    }

    private func saveCurrentPage() {
        if saving { return }
        let index = currentPage
        saving = true
        saveResult = nil
        let snapshot = detail
        let renamed = settings.renameOnSave
        Task {
            let base = SaveFileName.base(
                title: snapshot.title,
                userName: snapshot.userName,
                id: snapshot.id,
                page: index,
                renamed: renamed
            )
            let result = await ImageSaver.saveOriginal(
                candidates: PixivOriginal.candidates(snapshot.pageUrl(index), index: index),
                fileNameBase: base
            )
            switch result {
            case .success:
                saveResult = L10n.detailSavedPageToPhotos(String(describing: index + 1))
            case .failure(let error):
                let message = (error as? PixivError)?.message ?? error.localizedDescription
                saveResult = L10n.detailCouldnTSave(String(describing: message))
            }
            saving = false
        }
    }
}

/// 顶栏标题按字符数截断（折叠大标题 30sp，超过两行会顶出大片留白）。
private func shortenForTopBar(_ title: String, maxChars: Int = 20) -> String {
    if title.count <= maxChars { return title }
    return String(title.prefix(maxChars)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
}

/// 去掉简介里的 HTML 标签（`illustComment` 是富文本，直接展示会看到 `<br />`）。
private func stripHTML(_ html: String) -> String {
    guard !html.isEmpty else { return "" }
    var text = html
    text = text.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
    text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    text = text.replacingOccurrences(of: "&nbsp;", with: " ")
    text = text.replacingOccurrences(of: "&amp;", with: "&")
    text = text.replacingOccurrences(of: "&lt;", with: "<")
    text = text.replacingOccurrences(of: "&gt;", with: ">")
    text = text.replacingOccurrences(of: "&quot;", with: "\"")
    text = text.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}
