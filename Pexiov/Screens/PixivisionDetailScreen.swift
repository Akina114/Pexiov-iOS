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
    @State private var content: ArticleContent?
    @State private var loading = true
    @State private var scrollOffset: CGFloat = 0
    @State private var openingIllust = false

    private let repository = PixivRepository.shared

    private var url: String {
        item.url.isEmpty ? "https://www.pixivision.net/zh/a/\(item.id)" : item.url
    }

    private var title: String {
        let loaded = content?.title ?? ""
        return loaded.isEmpty ? item.title : loaded
    }

    private var tags: [String] { content?.tags ?? [] }
    private var nodes: [ArticleNode] { content?.nodes ?? [] }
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
                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: title,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: { router.pop() },
                trailing: AnyView(
                    ShareLink(item: "\(title)\n\(url)") {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(colors.onSurface)
                            .frame(width: 40, height: 40)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .pexiovGlass(Circle())
                    .accessibilityLabel(I18n.t("分享特辑"))
                )
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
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
        return RemoteImage(url: item.coverUrl, contentMode: .fill) {
            ZStack {
                colors.surfaceVariant
                TilePulseOverlay(isDark: colorScheme == .dark)
            }
        }
        .frame(width: coverWidth, height: coverWidth * 10 / 16)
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
                    coverBadge(I18n.t("漫画特辑"), icon: "book.closed.fill", accent: true)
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
                Text(I18n.t("特辑"))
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
                    Text(I18n.t("本文标签"))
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
        .padding(.vertical, 4)
    }

    private var failedSection: some View {
        NexioCard(cornerRadius: 20, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(colors.primary)
                    Text(I18n.t("正文没拿到，稍后重试"))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                }
                FlatTextButton(text: I18n.t("在浏览器里打开"), fullWidth: true) {
                    if let target = URL(string: url) { openURL(target) }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var sourceButton: some View {
        Button {
            if let target = URL(string: url) { openURL(target) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "safari")
                    .font(.system(size: 14, weight: .medium))
                Text(I18n.t("原文：pixivision"))
                    .font(.system(size: 13, weight: .medium))
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(colors.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(colors.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(colors.outline.opacity(0.12), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    @ViewBuilder
    private func nodeView(_ node: ArticleNode) -> some View {
        switch node {
        case .heading(let level, let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(colors.primary)
                    .frame(width: 4, height: level <= 2 ? 23 : 19)
                    .padding(.top, 3)
                Text(text)
                    .font(.system(size: level <= 2 ? 21 : 17, weight: .bold))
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
                .foregroundStyle(colors.onSurface.opacity(0.88))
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
                RoundedRectangle(cornerRadius: 16, style: .continuous)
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
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(colors.primaryContainer)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(colors.primary)
                    }
                    .frame(width: 34, height: 34)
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
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(colors.card)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(colors.outline.opacity(0.10), lineWidth: 0.8)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func openLink(_ raw: String) {
        switch PixivLink.parse(raw) {
        case .artwork(let id):
            guard !openingIllust else { return }
            openingIllust = true
            Task {
                let illust = await repository.illustDetail(id: id)
                openingIllust = false
                if let illust {
                    router.pushDetail(illust)
                } else if let target = URL(string: raw) {
                    openURL(target)
                }
            }
        default:
            if let target = URL(string: raw) { openURL(target) }
        }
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
    @State private var image: UIImage?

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
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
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
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .task(id: url) {
            if let cached = ImageLoader.cachedImage(for: url) {
                image = cached
                return
            }
            if let loaded = await ImageLoader.shared.image(for: url)?.value, !Task.isCancelled {
                image = loaded
            }
        }
    }
}
