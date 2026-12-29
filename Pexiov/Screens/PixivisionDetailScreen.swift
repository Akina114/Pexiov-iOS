import SwiftUI
import UIKit
import PexiovCore

/// 特辑正文（对应原版 `PixivisionDetailScreen.kt`）：
/// 抓原文 HTML 转成原生节点渲染（标题 / 段落 / 引用 / 图片 / 链接），标签可跳转搜索。
@MainActor
struct PixivisionDetailScreen: View {
    let item: PixivisionItem

    @EnvironmentObject private var router: AppRouter
    @Environment(\.pexiovColors) private var colors
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.displayScale) private var displayScale
    @State private var content: ArticleContent?
    @State private var loading = true
    @State private var scrollOffset: CGFloat = 0
    @State private var openingArtworkId: Int64?
    @StateObject private var toast = ToastPresenter()

    private let repository = PixivRepository.shared

    private var url: String {
        item.url.isEmpty ? "https://www.pixivision.net/zh/a/\(item.id)" : item.url
    }

    private var title: String {
        let loaded = content?.title ?? ""
        return loaded.isEmpty ? item.title : loaded
    }

    private var tags: [String] { content?.tags ?? [] }
    private var nodes: [ArticleNode] {
        let all = content?.nodes ?? []
        guard !item.coverUrl.isEmpty else { return all }
        return all.filter { node in
            if case .image(let url) = node, url == item.coverUrl { return false }
            return true
        }
    }
    private var related: [PixivisionItem] {
        (content?.related ?? []).filter { $0.id != item.id }
    }
    private var mangaFeature: Bool {
        MangaTags.isManga(item.category) || MangaTags.anyManga(tags)
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            LinearGradient(
                colors: [colors.primary.opacity(0.12), colors.pageBackground.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 320)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ScrollOffsetReporter()
                        cover
                        titleSection
                        if !tags.isEmpty {
                            tagSection
                        }
                        if loading {
                            articleSkeleton
                        } else if nodes.isEmpty {
                            failedSection
                        }
                        ForEach(Array(nodes.enumerated()), id: \.offset) { _, node in
                            nodeView(node)
                        }
                        if !nodes.isEmpty {
                            sourceButton
                        }
                        if !related.isEmpty {
                            relatedSection
                                .id("pixivision-related")
                        }
                        Spacer().frame(height: 20)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
                }
                .trackScrollOffset { scrollOffset = $0 }
                .task(id: content?.related.count) {
                    #if DEBUG
                    guard UserDefaults.standard.bool(forKey: "pexiovPixivisionBottom"),
                          content?.related.isEmpty == false else { return }
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    proxy.scrollTo("pixivision-related", anchor: .bottom)
                    #endif
                }
            }

            DetailTopBar(
                title: title,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    Menu {
                        ShareLink(item: "\(title)\n\(url)") {
                            Label(L10n.commonShare, systemImage: "square.and.arrow.up")
                        }
                        Button {
                            UIPasteboard.general.string = url
                            Haptics.shared.impact(.light)
                            toast.show(L10n.novelLinkCopied)
                        } label: {
                            Label(L10n.commonCopyLink, systemImage: "link")
                        }
                        if let target = URL(string: url) {
                            Link(destination: target) {
                                Label(L10n.commonOpenInBrowser, systemImage: "safari")
                            }
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(colors.onSurface)
                            .frame(width: 40, height: 40)
                            .contentShape(Circle())
                    }
                    .pexiovGlass(Circle())
                    .accessibilityLabel(L10n.pixivisionShareFeature)
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .modifier(ToastOverlay(presenter: toast))
        .task(id: url) {
            loading = true
            content = await PixivisionService.shared.fetchArticle(url: url)
            loading = false
        }
    }

    private var categoryLabel: String {
        let raw = item.category.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.caseInsensitiveCompare("pixivision") == .orderedSame ? "" : raw
    }

    private var cover: some View {
        let coverWidth = max(1, metrics.contentWidth - 32)
        return RemoteImage(url: item.coverUrl, contentMode: .fill, maxPixel: Int(coverWidth * displayScale)) {
            ZStack {
                colors.surfaceVariant
                TilePulseOverlay(isDark: colorScheme == .dark)
            }
        }
        .frame(width: coverWidth, height: coverWidth * 9 / 16)
        .clipped()
        .overlay(alignment: .top) {
            LinearGradient(
                colors: [Color.black.opacity(0.48), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(maxWidth: .infinity)
            .frame(height: 112)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            HStack(spacing: 8) {
                if !categoryLabel.isEmpty {
                    coverBadge(categoryLabel, icon: "rectangle.stack.fill", accent: false)
                }
                if mangaFeature {
                    coverBadge(L10n.pixivisionMangaFeature, icon: "book.closed.fill", accent: true)
                }
                Spacer(minLength: 0)
                coverBadge("pixivision", icon: "sparkles", accent: false)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(colors.onSurface.opacity(colorScheme == .dark ? 0.12 : 0.06), lineWidth: 0.8)
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.14),
            radius: 18,
            x: 0,
            y: 9
        )
    }

    private func coverBadge(_ text: String, icon: String, accent: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                .fill(accent ? colors.primary.opacity(0.95) : Color.black.opacity(0.38))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.6)
        )
    }

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text("PIXIVISION")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.4)
                Text("·")
                Text(L10n.pixivisionFeatures)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(colors.primary)

            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(colors.onSurface)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
    }

    private var tagSection: some View {
        NexioCard(cornerRadius: 20, padding: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    Image(systemName: "tag.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(colors.primary)
                    Text(L10n.pixivisionArticleTags)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                    Spacer(minLength: 0)
                    Text("\(tags.count)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(colors.surfaceVariant.opacity(0.8)))
                }
                ChipFlowLayout(spacing: 8) {
                    ForEach(tags, id: \.self) { tag in
                        let manga = MangaTags.isManga(tag)
                        Button {
                            Haptics.shared.impact(.light)
                            openTag(tag)
                        } label: {
                            Text("#\(tag)")
                                .font(.system(size: 12.5, weight: manga ? .semibold : .regular))
                                .foregroundStyle(manga ? colors.primary : colors.onSurface)
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(manga ? colors.tertiaryContainer : colors.surfaceVariant.opacity(0.62))
                                )
                                .overlay(
                                    Capsule(style: .continuous)
                                        .stroke(
                                            manga ? colors.primary.opacity(0.24) : colors.outline.opacity(0.10),
                                            lineWidth: 0.7
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var articleSkeleton: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array([18, 13, 13, 13, 13].enumerated()), id: \.offset) { index, height in
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(colors.surfaceVariant.opacity(0.72))
                        .frame(height: height)
                        .frame(maxWidth: index == 4 ? 220 : .infinity, alignment: .leading)
                        .overlay(alignment: .leading) {
                            TilePulseOverlay(isDark: colorScheme == .dark)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                }
            }
            ForEach(0..<2, id: \.self) { _ in
                VStack(spacing: 0) {
                    ZStack {
                        colors.surfaceVariant.opacity(0.72)
                        TilePulseOverlay(isDark: colorScheme == .dark)
                    }
                    .frame(height: 240)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(colors.surfaceVariant.opacity(0.72))
                            .frame(width: 180, height: 14)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(colors.surfaceVariant.opacity(0.72))
                            .frame(width: 110, height: 11)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(colors.card)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(colors.outline.opacity(colorScheme == .dark ? 0.20 : 0.08), lineWidth: 0.8)
                )
            }
        }
        .padding(.vertical, 4)
    }

    private var failedSection: some View {
        NexioCard(cornerRadius: 20, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(colors.primary)
                    Text(L10n.pixivisionCouldnTLoadTheArticle)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                }
                FlatTextButton(text: L10n.pixivisionOpenInBrowser, fullWidth: true) {
                    if let target = URL(string: url) { openURL(target) }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var sourceButton: some View {
        Button {
            Haptics.shared.impact(.light)
            if let target = URL(string: url) { openURL(target) }
        } label: {
            NexioCard(cornerRadius: 20, padding: 14) {
                HStack(spacing: 8) {
                    Image(systemName: "safari")
                        .font(.system(size: 14, weight: .medium))
                    Text(L10n.pixivisionOriginalPixivision)
                        .font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(colors.primary)
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    private var relatedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(colors.primary)
                Text(L10n.pixivisionRelatedFeatures)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: 0)
                Text("\(related.count)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(colors.surfaceVariant.opacity(0.8)))
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(related) { item in
                        RelatedFeatureCard(item: item) {
                            router.push(.pixivision(item))
                        }
                    }
                }
                .padding(.horizontal, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func nodeView(_ node: ArticleNode) -> some View {
        switch node {
        case .heading(let level, let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(colors.primary)
                    .frame(width: 4, height: level <= 2 ? 22 : 18)
                    .padding(.top, 3)
                Text(text)
                    .font(.system(size: level <= 2 ? 20 : 16, weight: .bold))
                    .foregroundStyle(colors.onSurface)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
        case .text(let text):
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(colors.onSurface.opacity(0.9))
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 2)
        case .quote(let text):
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(colors.primary.opacity(0.75))
                    .frame(width: 3)
                Text(text)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurface.opacity(0.82))
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(colors.surfaceVariant.opacity(0.46))
            )
        case .bullet(let text):
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(colors.primary.opacity(0.85))
                    .frame(width: 5, height: 5)
                    .padding(.top, 7)
                Text(text)
                    .font(.system(size: 15))
                    .foregroundStyle(colors.onSurface.opacity(0.88))
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 2)
        case .image(let url):
            ArticleImageView(url: url)
                .padding(.vertical, 2)
        case .link(let text, let url):
            Button {
                Haptics.shared.impact(.light)
                openLink(url)
            } label: {
                NexioCard(cornerRadius: 20, padding: 12) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(colors.primaryContainer)
                            Image(systemName: linkIcon(url))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(colors.primary)
                        }
                        .frame(width: 36, height: 36)
                        Text(text)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                }
            }
            .buttonStyle(.plain)
        case .work(let work):
            ArticleWorkCard(
                work: work,
                opening: openingArtworkId == work.artworkId,
                onOpenArtwork: { openWork(work) },
                onOpenArtist: { openArtist(work) }
            )
        case .articleCard(let item):
            EmbeddedArticleCard(item: item) {
                router.push(.pixivision(item))
            }
        }
    }

    private func linkIcon(_ raw: String) -> String {
        switch PixivLink.parse(raw) {
        case .artwork: return "photo"
        case .user: return "person"
        case .tag: return "number"
        case .pixivision: return "sparkles"
        default: return "arrow.up.right"
        }
    }

    private func openLink(_ raw: String) {
        switch PixivLink.parse(raw) {
        case .artwork(let id):
            openWork(id: id, fallback: raw)
        case .user(let id):
            router.push(.user(id))
        case .tag(let tag):
            openTag(tag)
        default:
            if let target = URL(string: raw) { openURL(target) }
        }
    }

    private func openWork(_ work: ArticleWork) {
        openWork(id: work.artworkId, fallback: work.artworkUrl)
    }

    private func openWork(id: Int64, fallback: String) {
        guard openingArtworkId == nil else { return }
        openingArtworkId = id
        Task {
            let illust = await repository.illustDetail(id: id)
            openingArtworkId = nil
            if let illust {
                router.pushDetail(illust)
            } else if let target = URL(string: fallback) {
                openURL(target)
            }
        }
    }

    private func openArtist(_ work: ArticleWork) {
        guard work.artistId > 0 else { return }
        router.push(.user(work.artistId))
    }

    private func openTag(_ tag: String) {
        SearchSession.shared.pendingQuery = tag
        SearchSession.shared.searchType = 0
        SettingsStore.shared.updateSearchSort(0)
        router.push(.search)
    }
}

@MainActor
private struct ArticleImageView: View {
    let url: String
    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    private var maxPixel: Int {
        min(1200, max(360, Int(metrics.contentWidth * displayScale)))
    }

    var body: some View {
        Group {
            if let image {
                let ratio = image.size.width > 0 && image.size.height > 0
                    ? image.size.width / image.size.height
                    : 16.0 / 9.0
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(ratio, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 560)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(colors.onSurface.opacity(colorScheme == .dark ? 0.12 : 0.06), lineWidth: 0.8)
                    )
                    .shadow(
                        color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.10),
                        radius: 14,
                        x: 0,
                        y: 6
                    )
            } else {
                ZStack {
                    colors.surfaceVariant
                    TilePulseOverlay(isDark: colorScheme == .dark)
                }
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
        .task(id: "\(url)#\(maxPixel)") {
            if let cached = ImageLoader.cachedImage(for: url, maxPixel: maxPixel) {
                image = cached
                return
            }
            if let loaded = await ImageLoader.shared.image(for: url, maxPixel: maxPixel)?.value, !Task.isCancelled {
                image = loaded
            }
        }
    }
}

/// 正文内嵌的特辑卡片（`article_card`）：缩略图 + 分类 + 标题。
@MainActor
private struct EmbeddedArticleCard: View {
    let item: PixivisionItem
    let onOpen: () -> Void

    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            onOpen()
        } label: {
            NexioCard(cornerRadius: 20, padding: 10) {
                HStack(spacing: 12) {
                    RemoteImage(
                        url: item.coverUrl,
                        contentMode: .fill,
                        maxPixel: Int(120 * displayScale)
                    ) {
                        ZStack {
                            colors.surfaceVariant
                            TilePulseOverlay(isDark: colorScheme == .dark)
                        }
                    }
                    .frame(width: 120, height: 76)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 5) {
                        if !item.category.isEmpty {
                            Text(item.category)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(colors.primary)
                                .lineLimit(1)
                        }
                        Text(item.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9, weight: .semibold))
                            Text("pixivision")
                                .font(.system(size: 10, weight: .semibold))
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(colors.onSurfaceVariant.opacity(0.7))
                        }
                        .foregroundStyle(colors.primary)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
    }
}

/// 底部相关特辑卡片：16:9 封面 + 标题，点击进入另一篇特辑。
@MainActor
private struct RelatedFeatureCard: View {
    let item: PixivisionItem
    let onOpen: () -> Void

    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    private let cardWidth: CGFloat = 248

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            onOpen()
        } label: {
            NexioCard(cornerRadius: 20, padding: 0) {
                VStack(spacing: 0) {
                    RemoteImage(
                        url: item.coverUrl,
                        contentMode: .fill,
                        maxPixel: Int(cardWidth * displayScale)
                    ) {
                        ZStack {
                            colors.surfaceVariant
                            TilePulseOverlay(isDark: colorScheme == .dark)
                        }
                    }
                    .frame(width: cardWidth, height: cardWidth * 9 / 16)
                    .clipped()

                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(height: 34, alignment: .topLeading)
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9, weight: .semibold))
                            Text("pixivision")
                                .font(.system(size: 10, weight: .semibold))
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(colors.onSurfaceVariant.opacity(0.7))
                        }
                        .foregroundStyle(colors.primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .frame(width: cardWidth, alignment: .leading)
                }
            }
            .frame(width: cardWidth)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
    }
}

/// 特辑里的作品卡：完整插画 + 标题 + 画师，点图/标题进作品详情，点画师进画师页。
@MainActor
private struct ArticleWorkCard: View {
    let work: ArticleWork
    let opening: Bool
    let onOpenArtwork: () -> Void
    let onOpenArtist: () -> Void

    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.pexMetrics) private var metrics
    @State private var image: UIImage?

    private var maxPixel: Int {
        min(1200, max(360, Int(metrics.contentWidth * displayScale)))
    }

    private var ratio: CGFloat {
        guard let image, image.size.width > 0, image.size.height > 0 else { return 0.72 }
        return image.size.width / image.size.height
    }

    /// 收藏 / 同步到喜欢用的作品壳；点开详情后会按接口返回补全其它字段。
    private var illust: Illust {
        Illust(
            rank: 0,
            id: work.artworkId,
            title: work.title,
            userName: work.artistName,
            userId: work.artistId,
            tags: [],
            width: 0,
            height: 0,
            viewCount: 0,
            thumbUrl: work.imageUrl
        )
    }

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    Button {
                        Haptics.shared.impact(.light)
                        onOpenArtwork()
                    } label: {
                        Group {
                            if let image {
                                Image(uiImage: image)
                                    .resizable()
                                    .aspectRatio(ratio, contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                                    .frame(maxHeight: 560)
                            } else {
                                ZStack {
                                    colors.surfaceVariant
                                    TilePulseOverlay(isDark: colorScheme == .dark)
                                }
                                .aspectRatio(0.72, contentMode: .fit)
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .background(image == nil ? colors.surfaceVariant : colors.card)
                        .clipped()
                        .overlay(alignment: .topTrailing) {
                            if opening {
                                ProgressView()
                                    .tint(.white)
                                    .padding(8)
                                    .background(Circle().fill(Color.black.opacity(0.42)))
                                    .padding(10)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.pixivisionArtwork(work.title))

                    FavoriteBadge(illust: illust, size: 30, iconSize: 14)
                        .padding(8)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        Haptics.shared.impact(.light)
                        onOpenArtwork()
                    } label: {
                        Text(work.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.pixivisionArtwork(work.title))

                    Button {
                        Haptics.shared.impact(.light)
                        onOpenArtist()
                    } label: {
                        HStack(spacing: 7) {
                            avatar
                            Text(work.artistName.isEmpty ? L10n.commonArtist : work.artistName)
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(colors.onSurfaceVariant.opacity(0.7))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(work.artistId <= 0)
                    .accessibilityLabel(L10n.detailArtist(work.artistName))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
        }
        .task(id: "\(work.imageUrl)#\(maxPixel)") {
            image = nil
            guard !work.imageUrl.isEmpty else { return }
            if let cached = ImageLoader.cachedImage(for: work.imageUrl, maxPixel: maxPixel) {
                image = cached
                return
            }
            guard let loaded = await ImageLoader.shared.image(for: work.imageUrl, maxPixel: maxPixel)?.value,
                  !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                image = loaded
            }
        }
    }

    @ViewBuilder
    private var avatar: some View {
        if work.avatarUrl.isEmpty {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(colors.onSurfaceVariant.opacity(0.6))
                .frame(width: 22, height: 22)
        } else {
            RemoteImage(url: work.avatarUrl, contentMode: .fill, maxPixel: Int(22 * displayScale * 2)) {
                Circle().fill(colors.surfaceVariant)
            }
            .frame(width: 22, height: 22)
            .clipShape(Circle())
        }
    }
}
