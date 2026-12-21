import SwiftUI
import PexiovCore

/// 网格卡片（对应原版 `IllustTile.kt`）：
/// 完整封面（按作品原始宽高比，不裁切）+ 底部倒影玻璃模糊带（标题 / 作者 / 收藏数 / 名次）。
/// 加载渐进：占位灰卡 + 脉冲 → 64px 模糊预览 → 512px 完整封面 + 倒影 + 主色，整体淡入。
@MainActor
struct IllustTile: View {
    let illust: Illust
    var showRank: Bool = true
    var onClick: () -> Void = {}

    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.pexiovTransitionNamespace) private var zoomNamespace
    @Environment(\.pexiovZoomContext) private var zoomContext

    @State private var artwork: CardArtwork?
    @State private var preview: CardPreview?
    @State private var previewOpacity: Double = 0
    @State private var fadeOpacity: Double = 0
    @State private var cardColor: Color = Color(hex: 0xE7E7EC)

    private var ratio: CGFloat {
        if illust.width > 0 && illust.height > 0 {
            return min(max(CGFloat(illust.width) / CGFloat(illust.height), 0.2), 5.0)
        }
        return 0.75
    }

    private var scale: CGFloat {
        switch settings.gridRowScale {
        case 0: return 0.85
        case 2: return 1.2
        default: return 1.0
        }
    }

    private var dense: Bool { settings.gridColumns >= 4 }
    private var bandHeight: CGFloat { (dense ? 42 : 54) * scale }
    private var imageURL: String { settings.masterImage ? illust.masterUrl : illust.coverUrl }
    private var placeholderColor: Color { colorScheme == .dark ? Color(hex: 0x2B2B30) : Color(hex: 0xE7E7EC) }
    private var waiting: Bool { artwork == nil && preview == nil }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .aspectRatio(ratio, contentMode: .fit)
                .frame(maxWidth: .infinity)
            Color.clear
                .frame(height: bandHeight)
        }
        .background(cardColor)
        .overlay {
            GeometryReader { geo in
                let w = geo.size.width
                let coverH = w / ratio
                ZStack(alignment: .topLeading) {
                    if waiting {
                        TilePulseOverlay(isDark: colorScheme == .dark)
                            .frame(width: w, height: coverH + bandHeight)
                    }
                    if let preview, artwork == nil {
                        Image(decorative: preview.image, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: w, height: coverH, alignment: .center)
                            .clipped()
                            .opacity(previewOpacity)
                    }
                    if let art = artwork {
                        IllustReflectionArtworkView(
                            clearImage: art.image,
                            reflectionImage: art.reflection,
                            bandHeight: bandHeight
                        )
                        .frame(width: w, height: coverH + bandHeight)
                        .opacity(fadeOpacity)

                        infoOverlay(width: w, coverH: coverH)
                            .opacity(fadeOpacity)
                    }
                }
            }
        }
        .overlay(alignment: .topLeading) {
            FavoriteBadge(illust: illust, size: dense ? 26 : 30, iconSize: dense ? 12 : 14)
                .padding(8)
        }
        .overlay(alignment: .topTrailing) {
            if let label = illust.pageLabel {
                Text(label)
                    .font(.system(size: 10))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.42)))
                    .padding(.top, 8)
                    .padding(.trailing, 8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            Haptics.shared.impact(.light)
            onClick()
        }
        .task(id: imageURL) {
            await loadArtwork()
        }
        .zoomTransitionSource(
            id: ZoomContext.sourceID(context: zoomContext, illustId: illust.id),
            namespace: zoomNamespace
        )
    }

    @ViewBuilder
    private func infoOverlay(width: CGFloat, coverH: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(illust.title)
                .font(.system(size: dense ? 12 : 14, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
            HStack(spacing: 4) {
                if showRank && illust.rank > 0 {
                    Text("#\(illust.rank)")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
                if !dense {
                    Text(illust.userName)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
                if illust.bookmarkCount > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: dense ? 8 : 10))
                            .foregroundStyle(.white.opacity(0.68))
                        Text(formatCount(illust.bookmarkCount))
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.68))
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(.leading, dense ? 8 : 12)
        .padding(.trailing, dense ? 8 : 12)
        .padding(.top, dense ? 2 : 4)
        .padding(.bottom, dense ? 0 : 8)
        .frame(width: width, height: bandHeight, alignment: dense ? .topLeading : .leading)
        .offset(y: coverH)
    }

    private func loadArtwork() async {
        let url = imageURL
        artwork = nil
        preview = nil
        previewOpacity = 0
        fadeOpacity = 0
        cardColor = placeholderColor
        guard !url.isEmpty else { return }

        if let cachedPreview = await CardCache.shared.peekPreview(url) {
            preview = cachedPreview
            cardColor = cachedPreview.infoColor.color
            previewOpacity = 1
        }
        if let cached = await CardCache.shared.peek(url) {
            artwork = cached
            preview = nil
            cardColor = cached.infoColor.color
            fadeOpacity = 1
            return
        }

        let loaded = await CardCache.shared.load(url: url) { pv in
            // 完整素材已就绪时不再用迟到的预览覆盖主色
            guard artwork == nil else { return }
            preview = pv
            withAnimation(.easeInOut(duration: 0.3)) {
                previewOpacity = 1
            }
            withAnimation(.easeInOut(duration: 0.36)) {
                cardColor = pv.infoColor.color
            }
        }
        guard !Task.isCancelled, let loaded else { return }
        artwork = loaded
        withAnimation(.easeInOut(duration: 0.36)) {
            cardColor = loaded.infoColor.color
        }
        withAnimation(.easeInOut(duration: 0.26)) {
            fadeOpacity = 1
        }
        // 淡入结束后撤掉底下那层预览图，少画一层
        try? await Task.sleep(nanoseconds: 300_000_000)
        if !Task.isCancelled {
            preview = nil
        }
    }
}

/// 等待首张预览时的脉冲层。
@MainActor
struct TilePulseOverlay: View {
    let isDark: Bool
    @State private var pulse: Double = 0.35

    var body: some View {
        let maxAlpha = isDark ? 0.09 : 0.55
        (isDark ? Color(hex: 0x3A3A44) : Color.white)
            .opacity(pulse * maxAlpha)
            .onAppear {
                pulse = 0.35
                withAnimation(.easeInOut(duration: 0.76).repeatForever(autoreverses: true)) {
                    pulse = 1.0
                }
            }
    }
}

/// 占位格：灰底圆角卡（高 = 宽 × 2）+ 脉冲。
@MainActor
struct TileSkeleton: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let base = colorScheme == .dark ? Color(hex: 0x2B2B30) : Color(hex: 0xE7E7EC)
        Color.clear
            .aspectRatio(0.5, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .background(base)
            .overlay {
                TilePulseOverlay(isDark: colorScheme == .dark)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// 推荐标签卡片：缩略图当底，标签名压在上面。
@MainActor
struct TagTile: View {
    let tag: RecommendedTag
    let onClick: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .bottomLeading) {
                if tag.thumbUrl.isEmpty {
                    LinearGradient(
                        colors: [colors.primary.opacity(0.85), colors.primary.opacity(0.45)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                } else {
                    // fill 模式的图片会超出提议尺寸；先固定到卡片尺寸并裁切，
                    // 避免内容溢出盖住标题或与上下相邻标签重叠。
                    RemoteImage(url: tag.thumbUrl, contentMode: .fill) {
                        colors.primary.opacity(0.4)
                    }
                    .frame(width: size.width, height: size.height)
                    .clipped()
                }
                LinearGradient(colors: [.clear, Color.black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tag.tag)
                        .font(.system(size: 10))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if tag.bookmarkCount > 0 {
                        Text(I18n.f("{0} 收藏", String(describing: formatCount(tag.bookmarkCount))))
                            .font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .frame(width: size.width, height: size.height, alignment: .bottomLeading)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .onTapGesture {
                Haptics.shared.impact(.light)
                onClick()
            }
        }
    }
}
