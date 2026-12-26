import SwiftUI
import UIKit
import PexiovCore

/// 小说详情页（对应原版 v1.6.122 的 `NovelScreen.kt`）：
/// 封面 + 标题 + 类型/日期 → 作者 → 统计 → 简介（可翻译）→ 系列 → 标签译文 → 底部开始阅读。
/// 正文与翻译在 `NovelReaderScreen` 中显示。
@MainActor
struct NovelScreen: View {
    let novel: Novel

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var ai = AiSettings.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var novelFavorites = NovelFavoritesStore.shared
    @StateObject private var toast = ToastPresenter()

    @State private var detail: Novel?
    @State private var error: String?
    @State private var loading = true
    @State private var scrollOffset: CGFloat = 0
    @State private var descExpanded = false
    @State private var descModel: TranslatedTextModel?

    private let repository = PixivRepository.shared

    private var shown: Novel { detail ?? novel }

    private var isMuted: Bool {
        mutes.hidden(id: shown.id, userId: shown.userId, tags: shown.tags, novel: true)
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

    private var dateLabel: String {
        let raw = shown.createDate
        guard raw.count >= 10 else { return "" }
        return String(raw.prefix(10))
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()

            if isMuted {
                mutedPlaceholder
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        ScrollOffsetReporter()
                        headerCard
                        statsCard
                        if !shown.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            descriptionCard
                        }
                        if let series = shown.seriesTitle {
                            SeriesLinkCard(title: series, order: shown.seriesOrder) {
                                if let id = shown.seriesId, id > 0 {
                                    router.push(.series(SeriesRef(id: id, title: series, novel: true)))
                                }
                            }
                        }
                        if !shown.tags.isEmpty {
                            tagsCard
                        }
                        InlineCommentsView(
                            novel: true,
                            workId: shown.id,
                            workTitle: shown.title
                        )
                        if loading {
                            ProgressView()
                                .padding(.vertical, 18)
                        } else if let error {
                            Text(error)
                                .font(.system(size: 13))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                        Spacer().frame(height: 12)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                    .padding(.bottom, 12)
                }
                .trackScrollOffset { scrollOffset = $0 }
            }

            DetailTopBar(
                title: I18n.t("小说"),
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: isMuted ? nil : AnyView(topTrailing)
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .safeAreaInset(edge: .bottom) {
            if !isMuted {
                bottomBar
            }
        }
        .modifier(ToastOverlay(presenter: toast))
        .onChange(of: novelFavorites.lastError) { _, message in
            if let message, !message.isEmpty {
                toast.show(message)
                novelFavorites.clearError()
            }
        }
        .task(id: novel.id) {
            await load()
        }
    }

    // MARK: - 卡片

    private var headerCard: some View {
        NexioCard(cornerRadius: 20, padding: 14) {
            HStack(alignment: .top, spacing: 14) {
                RemoteImage(url: shown.coverUrl, contentMode: .fill) {
                    colors.surfaceVariant
                }
                .frame(width: 84, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.surfaceVariant))

                VStack(alignment: .leading, spacing: 6) {
                    Text(shown.title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Text(I18n.t("小说"))
                        if shown.isOriginal {
                            Text("· \(I18n.t("原创"))")
                        }
                        if !dateLabel.isEmpty {
                            Text("· \(dateLabel)")
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
                    Text("PID \(shown.id)")
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            UIPasteboard.general.string = String(shown.id)
                            Haptics.shared.impact(.light)
                            toast.show(I18n.t("已复制到剪贴板"))
                        }
                    AuthorRow(
                        userName: shown.userName,
                        userId: shown.userId,
                        meta: "",
                        onOpenUser: { router.push(.user($0)) }
                    )
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var statsCard: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            HStack(spacing: 0) {
                statItem(I18n.t("收藏"), value: formatCount(shown.bookmarkCount), icon: "heart")
                divider
                statItem(I18n.t("浏览"), value: formatCount(shown.viewCount), icon: "eye")
                divider
                statItem(I18n.t("字数"), value: shown.charLabel.isEmpty ? "—" : shown.charLabel, icon: "text.alignleft")
                divider
                statItem(
                    I18n.t("阅读"),
                    value: shown.readMinutes > 0 ? I18n.f("{0} 分钟", String(shown.readMinutes)) : "—",
                    icon: "clock"
                )
            }
            .padding(.vertical, 12)
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(colors.dividerLine)
            .frame(width: 0.6, height: 30)
    }

    private func statItem(_ title: String, value: String, icon: String) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9))
                Text(value)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(colors.onSurface)
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(colors.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity)
    }

    private var descriptionCard: some View {
        NexioCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(I18n.t("简介"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                    Spacer(minLength: 0)
                    if let descModel {
                        TranslatePill(model: descModel) {
                            toast.show(I18n.t("翻译失败了，晚点再试喵"))
                        }
                    }
                }
                Text(descModel?.text ?? shown.description)
                    .font(.system(size: 13))
                    .foregroundStyle(colors.onSurface)
                    .lineSpacing(3)
                    .lineLimit(descExpanded ? nil : 5)
                    .fixedSize(horizontal: false, vertical: true)
                if shown.description.count > 110 || descExpanded {
                    Button {
                        Haptics.shared.impact(.light)
                        withAnimation(.easeInOut(duration: 0.18)) { descExpanded.toggle() }
                    } label: {
                        Text(descExpanded ? I18n.t("收起") : I18n.t("展开"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(colors.primary)
                            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var tagsCard: some View {
        NexioCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(I18n.t("标签"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                ChipFlowLayout(spacing: 8) {
                    ForEach(shown.tags, id: \.self) { tag in
                        TagChip(tag: tag, translation: shown.tagTranslations[tag] ?? "") {
                            openTag(tag)
                        }
                    }
                }
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 10) {
            FlatTextButton(text: I18n.t("开始阅读"), primary: true, fullWidth: true, icon: "book") {
                router.push(.novelReader(shown))
            }
            Menu {
                Button {
                    saveTxt()
                } label: {
                    Label(I18n.t("保存为 txt"), systemImage: "arrow.down.to.line")
                }
                Button {
                    copyLink()
                } label: {
                    Label(I18n.t("复制链接"), systemImage: "link")
                }
                if let url = URL(string: "https://www.pixiv.net/novel/show.php?id=\(shown.id)") {
                    ShareLink(item: url) {
                        Label(I18n.t("分享"), systemImage: "square.and.arrow.up")
                    }
                }
                if let url = URL(string: "https://www.pixiv.net/novel/show.php?id=\(shown.id)") {
                    Link(destination: url) {
                        Label(I18n.t("在浏览器打开"), systemImage: "safari")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(colors.card))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var topTrailing: some View {
        HStack(spacing: 8) {
            GlassIconButton(
                systemName: novelFavorites.isLiked(shown.id) ? "heart.fill" : "heart",
                label: novelFavorites.isLiked(shown.id) ? I18n.t("取消喜欢") : I18n.t("喜欢")
            ) {
                Haptics.shared.impact(.light)
                withAnimation(.easeOut(duration: 0.18)) {
                    novelFavorites.toggle(shown)
                }
            }
            Menu {
            if let entry = MuteEntry.novel(id: shown.id, title: shown.title) {
                Button {
                    mutes.setMuted(entry, true)
                } label: {
                    Label(I18n.t("屏蔽此小说"), systemImage: "eye.slash")
                }
            }
            if let entry = MuteEntry.user(id: shown.userId, name: shown.userName) {
                Button {
                    mutes.setMuted(entry, true)
                } label: {
                    Label(I18n.t("屏蔽画师"), systemImage: "person.crop.circle.badge.xmark")
                }
            }
            if !shown.tags.isEmpty {
                Divider()
                ForEach(shown.tags, id: \.self) { tag in
                    Button {
                        if let entry = MuteEntry.tag(name: tag) {
                            mutes.setMuted(entry, true)
                        }
                    } label: {
                        Text(I18n.f("屏蔽标签 #{0}", tag))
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
        }
    }

    private var mutedPlaceholder: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            Image(systemName: "eye.slash")
                .font(.system(size: 34))
                .foregroundStyle(colors.onSurfaceVariant)
            Text(I18n.t("此小说已被屏蔽"))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(colors.onSurface)
            if !mutedEntries.isEmpty {
                NexioCard(cornerRadius: 20, padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(mutedEntries.enumerated()), id: \.element.key) { index, entry in
                            HStack(spacing: 10) {
                                Image(systemName: entry.kind == .user ? "person.crop.circle.badge.xmark" : "eye.slash")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                    .frame(width: 22)
                                Text(entry.label)
                                    .font(.system(size: 13))
                                    .foregroundStyle(colors.onSurface)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                FlatTextButton(text: I18n.t("解除")) {
                                    Haptics.shared.impact(.light)
                                    mutes.setMuted(entry, false)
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
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 动作

    private func load() async {
        loading = true
        error = nil
        _ = HistoryStore.shared.openNovel(novel)
        let loaded = await repository.novelDetail(id: novel.id)
        if let loaded {
            detail = loaded
            let model = TranslatedTextModel(original: loaded.description, language: ai.targetLang)
            model.loadCached()
            descModel = model
        } else {
            error = I18n.t("加载失败")
        }
        loading = false
    }

    private func openTag(_ tag: String) {
        SearchSession.shared.pendingQuery = SearchQuery.tagToken(tag)
        SearchSession.shared.searchType = 0
        SettingsStore.shared.updateSearchSort(0)
        router.push(.search)
    }

    private func copyLink() {
        UIPasteboard.general.string = "https://www.pixiv.net/novel/show.php?id=\(shown.id)"
        Haptics.shared.impact(.light)
        toast.show(I18n.t("已复制链接"))
    }

    private func saveTxt() {
        guard let content = detail?.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            toast.show(I18n.t("正文还没加载好"))
            return
        }
        let snapshot = shown
        Task {
            var text = "\(snapshot.title)\n\(snapshot.userName)\n"
            if let series = snapshot.seriesTitle {
                text += "系列：\(series)\n"
            }
            text += "PID \(snapshot.id)\n\n\(content)"
            let result = await NovelSaver.saveText(
                fileName: "pixiv_novel_\(snapshot.id).txt",
                subDir: SettingsStore.shared.saveByType ? I18n.t("小说") : "",
                text: text
            )
            switch result {
            case .success:
                toast.show(I18n.t("已保存到 文件 App › Pexiov › NexioPixiv"))
            case .failure(let error):
                toast.show(I18n.f("保存失败：{0}", error.localizedDescription))
            }
        }
    }
}

private struct SeriesLinkCard: View {
    let title: String
    let order: Int?
    let action: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            NexioCard(cornerRadius: 20, padding: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "books.vertical")
                        .font(.system(size: 18))
                        .foregroundStyle(colors.primary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(1)
                        if let order, order > 0 {
                            Text(I18n.f("第 {0} 话", String(order)))
                                .font(.system(size: 10.5))
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
