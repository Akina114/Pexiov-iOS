import SwiftUI
import PexiovCore

/// 作品详情页（对应原版 `DetailScreen.kt`）：
/// 渐进模糊 + 折叠大标题顶栏（返回 / 星标直切）、主图 + 多页缩略条、作者行、保存原图 / 全部、相关推荐。
@MainActor
struct DetailScreen: View {
    let illust: Illust
    /// 从卡片点击进来时的 zoom 来源 ID（iOS 18+ 原生 zoom 转场用）。
    let zoomSourceID: String?
    /// 私密收藏等入口进入时不写入浏览历史。
    let recordHistory: Bool

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @Environment(\.pexiovTransitionNamespace) private var zoomNamespace
    @ObservedObject private var favorites = FavoritesStore.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var downloadQueue = DownloadQueue.shared

    @State private var detail: Illust
    @State private var pageIndex = 0
    @State private var related: [Illust] = []
    @State private var scrollOffset: CGFloat = 0
    @State private var saving = false
    @State private var saveResult: String?
    @State private var seriesOpeningId: Int64 = 0
    @State private var seriesProblem: String?
    @State private var showDownloadDialog = false

    private let repository = PixivRepository.shared

    private var shownRelated: [Illust] {
        ContentFilter.visible(related)
    }

    init(illust: Illust, zoomSourceID: String? = nil, recordHistory: Bool = true) {
        self.illust = illust
        self.zoomSourceID = zoomSourceID
        self.recordHistory = recordHistory
        _detail = State(initialValue: illust)
    }

    private var starred: Bool {
        favorites.contains(illust.id)
    }

    private var barTitle: String {
        shortenForTopBar(illust.title)
    }

    private var mainRatio: CGFloat {
        if detail.width > 0 && detail.height > 0 {
            return CGFloat(detail.width) / CGFloat(detail.height)
        }
        return 0.7
    }

    private var detailInfoText: String {
        if detail.pageCount > 1 {
            return "\(detail.width)×\(detail.height) · 共 \(detail.pageCount) 页 · PID \(detail.id)"
        }
        return "\(detail.width)×\(detail.height) · PID \(detail.id)"
    }

    private var saveAllLabel: String {
        if saving {
            return saveResult ?? "保存中…"
        }
        if detail.pageCount > 1 {
            return "保存全部 · 共 \(detail.pageCount) 页"
        }
        return "保存原图到相册"
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    ScrollOffsetReporter()

                    mainImage

                    if detail.pageCount > 1 {
                        thumbnailStrip
                    }

                    infoCard

                    if detail.seriesId > 0 {
                        seriesCard
                    }

                    if detail.pageCount > 1 {
                        FlatTextButton(
                            text: "开始阅读 · 共 \(detail.pageCount) 页",
                            primary: true,
                            fullWidth: true
                        ) {
                            openViewer(at: pageIndex)
                        }
                    }

                    FlatTextButton(
                        text: saveAllLabel,
                        primary: true,
                        enabled: !saving,
                        fullWidth: true
                    ) {
                        saveAllPages()
                    }

                    FlatTextButton(
                        text: "下载原图到应用",
                        fullWidth: true
                    ) {
                        showDownloadDialog = true
                    }

                    if detail.pageCount > 1 {
                        FlatTextButton(
                            text: "只保存第 1 页",
                            enabled: !saving,
                            fullWidth: true
                        ) {
                            saveFirstPage()
                        }
                    }

                    if let saveResult {
                        Text(saveResult)
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if !shownRelated.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            SmallTitle(text: "相关推荐")
                                .padding(.top, 4)
                            ForEach(shownRelated) { item in
                                IllustCard(illust: item) {
                                    router.pushDetail(item, sourceContext: ZoomContext.related(illust.id))
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                    }

                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: true, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: barTitle,
                showLargeTitle: true,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    HStack(spacing: 8) {
                        Menu {
                            Button {
                                favorites.edit(detail)
                            } label: {
                                Label("收藏与标签…", systemImage: "heart.text.square")
                            }
                            Divider()
                            Button {
                                if let entry = MuteEntry.work(id: detail.id, title: detail.title) {
                                    mute(entry, leave: true)
                                }
                            } label: {
                                Label("屏蔽此作品", systemImage: "eye.slash")
                            }
                            if let entry = MuteEntry.user(id: detail.userId, name: detail.userName) {
                                Button {
                                    mute(entry, leave: false)
                                } label: {
                                    Label("屏蔽画师", systemImage: "person.crop.circle.badge.xmark")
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
                                        Text("屏蔽标签 #\(tag)")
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
                            label: starred ? "取消星标" : "加星标",
                            onLongPress: { favorites.edit(detail) }
                        ) {
                            toggleStar()
                        }
                    }
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: illust.id) {
            if recordHistory {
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
                updated.seriesId = loaded.seriesId > 0 ? loaded.seriesId : illust.seriesId
                updated.seriesTitle = loaded.seriesTitle.isEmpty ? illust.seriesTitle : loaded.seriesTitle
                updated.seriesOrder = loaded.seriesOrder > 0 ? loaded.seriesOrder : illust.seriesOrder
                updated.seriesPrevId = loaded.seriesPrevId > 0 ? loaded.seriesPrevId : illust.seriesPrevId
                updated.seriesNextId = loaded.seriesNextId > 0 ? loaded.seriesNextId : illust.seriesNextId
                detail = updated
            }
            if recordHistory, detail.seriesId > 0 {
                SeriesStore.shared.markRead(
                    ref: SeriesRef(id: detail.seriesId, title: detail.seriesTitle, novel: false),
                    workId: detail.id
                )
            }
        }
        .task(id: illust.id) {
            let list = await repository.related(id: illust.id)
            withAnimation(.easeOut(duration: 0.2)) {
                related = Array(list.prefix(12))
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
    }

    private var downloadDialog: some View {
        let total = max(detail.pageCount, 1)
        let current = min(max(pageIndex, 0), total - 1)
        return OverlayDialog(
            title: "下载到应用",
            summary: detail.isUgoira
                ? "动图能播放，下载只保存静态封面喵"
                : (detail.title.isEmpty ? "PID \(detail.id)" : detail.title)
        ) {
            VStack(spacing: 8) {
                FlatTextButton(
                    text: detail.isUgoira
                        ? "保存封面"
                        : (total > 1 ? "下载当前页 · \(current + 1) / \(total)" : "下载原图"),
                    primary: true,
                    fullWidth: true
                ) {
                    enqueueDownload(indices: [current])
                }
                if total > 1 {
                    FlatTextButton(text: "下载全部 · \(total) 页", fullWidth: true) {
                        enqueueDownload(indices: Array(0..<total))
                    }
                }
                HStack(spacing: 10) {
                    FlatTextButton(text: "取消", fullWidth: true) {
                        showDownloadDialog = false
                    }
                    FlatTextButton(text: "下载队列", fullWidth: true) {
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
            saveResult = "下载记录异常，请在下载队列中重试"
        } else if added == 0 {
            saveResult = "所选页已在下载记录中"
        } else if downloadQueue.state.paused {
            saveResult = "已加入下载队列 · \(added) 页 · 已暂停"
        } else {
            saveResult = "已加入下载队列 · \(added) 页"
        }
    }

    @ViewBuilder
    private var mainImage: some View {
        if detail.isUgoira {
            UgoiraPlayerView(illust: detail)
                .frame(maxWidth: .infinity)
                .aspectRatio(mainRatio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        } else {
            Button {
                openViewer(at: pageIndex)
            } label: {
                RemoteImage(url: detail.pageUrl(pageIndex), contentMode: .fit) {
                    colors.surfaceVariant
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(mainRatio, contentMode: .fit)
                .background(colors.surfaceVariant)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.plain)
            .zoomTransitionSource(
                id: ZoomContext.viewerSourceID(illustId: detail.id),
                namespace: zoomNamespace
            )
        }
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
                        RemoteImage(url: detail.pageUrl(index, thumb: true), contentMode: .fill) {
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
                    .accessibilityLabel("第 \(index + 1) 页")
                }
            }
        }
    }

    @ViewBuilder
    private var infoCard: some View {
        NexioCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(illust.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                AuthorRow(
                    userName: illust.userName,
                    userId: illust.userId,
                    meta: "#\(illust.rank) · \(illust.viewCount) 浏览",
                    onOpenUser: { router.push(.user($0)) }
                )
                if !illust.tags.isEmpty {
                    Text(illust.tags.map { "#\($0)" }.joined(separator: "  "))
                        .font(.system(size: 10.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
                Text(detailInfoText)
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var seriesCard: some View {
        NexioCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text(detail.seriesLabel ?? "系列「\(detail.seriesTitle.isEmpty ? "连载" : detail.seriesTitle)」")
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                FlatTextButton(text: "系列目录与追更", primary: true, fullWidth: true) {
                    router.push(.series(SeriesRef(id: detail.seriesId, title: detail.seriesTitle, novel: false)))
                }
                if detail.seriesPrevId > 0 || detail.seriesNextId > 0 {
                    HStack(spacing: 12) {
                        FlatTextButton(
                            text: "上一话",
                            enabled: detail.seriesPrevId > 0 && seriesOpeningId == 0,
                            fullWidth: true
                        ) {
                            openSeriesChapter(detail.seriesPrevId)
                        }
                        FlatTextButton(
                            text: "下一话",
                            enabled: detail.seriesNextId > 0 && seriesOpeningId == 0,
                            fullWidth: true
                        ) {
                            openSeriesChapter(detail.seriesNextId)
                        }
                    }
                }
                let status: String? = seriesOpeningId > 0 ? "加载中…" : seriesProblem
                if let status {
                    Text(status)
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            }
        }
    }

    private func openSeriesChapter(_ id: Int64) {
        guard id > 0, seriesOpeningId == 0 else { return }
        seriesOpeningId = id
        seriesProblem = nil
        Task {
            let work = await repository.illustDetail(id: id)
            seriesOpeningId = 0
            guard let work, work.id == id else {
                seriesProblem = "加载失败，请重试"
                return
            }
            guard ContentFilter.visible(work) else {
                seriesProblem = "此章节已被过滤或屏蔽"
                return
            }
            router.pushDetail(work)
        }
    }

    private func mute(_ entry: MuteEntry, leave: Bool) {
        Haptics.shared.impact(.light)
        mutes.setMuted(entry, true)
        if leave {
            router.pop()
        } else {
            saveResult = "已屏蔽：\(entry.label)"
        }
    }

    private func toggleStar() {
        favorites.toggle(detail)
        Haptics.shared.impact(.light)
    }

    private func openViewer(at index: Int) {
        let clamped = min(max(index, 0), max(detail.pageCount - 1, 0))
        let spec = ViewerSpec(
            urls: detail.pageUrls,
            startIndex: clamped,
            aspectRatio: detail.height > 0 ? CGFloat(detail.width) / CGFloat(detail.height) : 0,
            thumbs: detail.pageUrls.indices.map { detail.pageUrl($0, thumb: true) },
            illustId: detail.id,
            zoomSourceID: ZoomContext.viewerSourceID(illustId: detail.id),
            isManga: detail.isManga
        )
        router.push(.viewer(spec))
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
                saveResult = "保存中 \(index + 1) / \(total)"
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
                saveResult = "已保存 \(ok) 张原图到相册"
            } else {
                saveResult = "保存了 \(ok) / \(total) 张原图，其余失败"
            }
            saving = false
        }
    }

    private func saveFirstPage() {
        if saving { return }
        saving = true
        saveResult = nil
        let snapshot = detail
        let renamed = settings.renameOnSave
        Task {
            let base = SaveFileName.base(
                title: snapshot.title,
                userName: snapshot.userName,
                id: snapshot.id,
                page: 0,
                renamed: renamed
            )
            let result = await ImageSaver.saveOriginal(
                candidates: PixivOriginal.candidates(snapshot.pageUrl(0), index: 0),
                fileNameBase: base
            )
            switch result {
            case .success:
                saveResult = "已保存第 1 页到相册"
            case .failure(let error):
                let message = (error as? PixivError)?.message ?? error.localizedDescription
                saveResult = "保存失败：\(message)"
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
