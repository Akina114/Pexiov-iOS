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
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ScrollOffsetReporter()
                    cover
                    titleRow
                    if !tags.isEmpty {
                        tagSection
                    }
                    if !loading, nodes.isEmpty {
                        failedSection
                    }
                    ForEach(Array(nodes.enumerated()), id: \.offset) { _, node in
                        nodeView(node)
                    }
                    if !nodes.isEmpty {
                        Button {
                            if let target = URL(string: url) { openURL(target) }
                        } label: {
                            Text(I18n.t("原文：pixivision"))
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .padding(.top, 8)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer().frame(height: 32)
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

    private var cover: some View {
        RemoteImage(url: item.coverUrl, contentMode: .fill) {
            colors.surfaceVariant
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(16.0 / 10.0, contentMode: .fit)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            if mangaFeature {
                Text(I18n.t("漫画特辑"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(colors.primary)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(colors.tertiaryContainer)
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private var tagSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(I18n.t("本文标签"))
                .font(.system(size: 11))
                .foregroundStyle(colors.onSurfaceVariant)
            ChipFlowLayout(spacing: 8) {
                ForEach(tags, id: \.self) { tag in
                    let manga = MangaTags.isManga(tag)
                    Button {
                        Haptics.shared.impact(.light)
                        openTag(tag)
                    } label: {
                        Text("#\(tag)")
                            .font(.system(size: 12))
                            .foregroundStyle(manga ? colors.primary : colors.onSurface)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(manga ? colors.tertiaryContainer : colors.surfaceVariant.opacity(0.5))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var failedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(I18n.t("正文没拿到，稍后重试"))
                .font(.system(size: 13))
                .foregroundStyle(colors.onSurfaceVariant)
            FlatTextButton(text: I18n.t("在浏览器里打开")) {
                if let target = URL(string: url) { openURL(target) }
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func nodeView(_ node: ArticleNode) -> some View {
        switch node {
        case .heading(let level, let text):
            Text(text)
                .font(.system(size: level <= 2 ? 20 : 16, weight: .bold))
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
        case .text(let text):
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(colors.onSurfaceVariant)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .quote(let text):
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(colors.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(colors.surfaceVariant.opacity(0.35))
                )
        case .bullet(let text):
            HStack(alignment: .top, spacing: 6) {
                Text("·")
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurfaceVariant)
                Text(text)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .image(let url):
            ArticleImageView(url: url)
        case .link(let text, let url):
            Button {
                Haptics.shared.impact(.light)
                openLink(url)
            } label: {
                HStack(spacing: 8) {
                    Text(text)
                        .font(.system(size: 13))
                        .foregroundStyle(colors.primary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(colors.surfaceVariant.opacity(0.35))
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
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                colors.surfaceVariant
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
