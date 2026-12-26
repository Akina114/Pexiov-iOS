import SwiftUI
import PexiovCore

/// 网格卡片（对应原版 `IllustTile.kt`）：
/// 完整封面（按作品原始宽高比，不裁切）+ 底部倒影玻璃模糊带（标题 / 作者 / 收藏数 / 名次）。
/// 加载渐进：占位灰卡 + 脉冲 → 64px 模糊预览 → 512px 完整封面 + 倒影 + 主色，整体淡入。
@MainActor
struct IllustTile: View {
    let illust: Illust
    var showRank: Bool = true
    var selectionMode: Bool = false
    var isSelected: Bool = false
    var onLongPress: (() -> Void)? = nil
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
    @State private var longPressFiredAt: Date?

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
    private var bandHeight: CGFloat { (dense ? 48 : 76) * scale }
    private var imageURL: String { settings.masterImage ? illust.masterUrl : illust.coverUrl }
    private var placeholderColor: Color { colorScheme == .dark ? Color(hex: 0x2B2B30) : Color(hex: 0xE7E7EC) }
    private var waiting: Bool { artwork == nil && preview == nil }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .aspectRatio(ratio, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .overlay {
                    ZStack {
                        placeholderColor
                        if waiting {
                            TilePulseOverlay(isDark: colorScheme == .dark)
                        }
                        if let preview, artwork == nil {
                            Image(decorative: preview.image, scale: 1)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                                .opacity(previewOpacity)
                        }
                        if let art = artwork {
                            Image(decorative: art.image, scale: 1)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                                .opacity(fadeOpacity)
                        }
                    }
                    .clipped()
                }
                .overlay(alignment: .topLeading) {
                    if selectionMode {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(isSelected ? colors.primary : Color.white)
                            .background(Circle().fill(Color.black.opacity(0.36)))
                            .padding(8)
                    } else {
                        FavoriteBadge(illust: illust, size: dense ? 26 : 30, iconSize: dense ? 12 : 14)
                            .padding(8)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if let label = illust.pageLabel {
                        Text(label)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(Color.black.opacity(0.44)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.6))
                            .padding(.top, 8)
                            .padding(.trailing, 8)
                    }
                }

            infoArea
                .frame(height: bandHeight)
        }
        .background(colors.card)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            if selectionMode && !isSelected {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.black.opacity(0.22))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    selectionMode && isSelected ? colors.primary : colors.outline.opacity(colorScheme == .dark ? 0.20 : 0.08),
                    lineWidth: selectionMode && isSelected ? 2 : 0.8
                )
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.26 : 0.055),
            radius: 10,
            x: 0,
            y: 4
        )
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            if let firedAt = longPressFiredAt,
               Date().timeIntervalSince(firedAt) < 0.6 {
                longPressFiredAt = nil
                return
            }
            Haptics.shared.impact(.light)
            onClick()
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            guard !selectionMode, let onLongPress else { return }
            longPressFiredAt = Date()
            Haptics.shared.impact(.medium)
            onLongPress()
        }
        .task(id: imageURL) {
            await loadArtwork()
        }
        .zoomTransitionSource(
            id: ZoomContext.sourceID(context: zoomContext, illustId: illust.id),
            namespace: zoomNamespace
        )
    }

    private var infoArea: some View {
        VStack(alignment: .leading, spacing: dense ? 2 : 4) {
            Text(illust.title)
                .font(.system(size: dense ? 11.5 : 13.5, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(dense ? 1 : 2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 5) {
                if showRank && illust.rank > 0 {
                    Text("#\(illust.rank)")
                        .font(.system(size: dense ? 9 : 10.5, weight: .semibold))
                        .foregroundStyle(illust.rank <= 3 ? colors.primary : colors.onSurfaceVariant)
                        .lineLimit(1)
                }
                if !dense {
                    Text(illust.userName)
                        .font(.system(size: 10.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                Spacer(minLength: 2)
                if illust.bookmarkCount > 0 {
                    HStack(spacing: 2.5) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: dense ? 8.5 : 9.5))
                            .foregroundStyle(colors.primary.opacity(0.72))
                        Text(formatCount(illust.bookmarkCount))
                            .font(.system(size: dense ? 9 : 10.5, weight: .medium))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(.horizontal, dense ? 8 : 10)
        .padding(.vertical, dense ? 5 : 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: bandHeight, alignment: .topLeading)
    }

    private func loadArtwork() async {
        let url = imageURL
        artwork = nil
        preview = nil
        previewOpacity = 0
        fadeOpacity = 0
        guard !url.isEmpty else { return }

        if let cachedPreview = await CardCache.shared.peekPreview(url) {
            preview = cachedPreview
            previewOpacity = 1
        }
        if let cached = await CardCache.shared.peek(url) {
            artwork = cached
            preview = nil
            fadeOpacity = 1
            return
        }

        let loaded = await CardCache.shared.load(url: url) { pv in
            guard artwork == nil else { return }
            preview = pv
            withAnimation(.easeInOut(duration: 0.3)) {
                previewOpacity = 1
            }
        }
        guard !Task.isCancelled, let loaded else { return }
        artwork = loaded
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
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .bottomLeading) {
                if tag.thumbUrl.isEmpty {
                    ZStack {
                        (colorScheme == .dark ? Color(hex: 0x2B2B30) : Color(hex: 0xE7E7EC))
                        TilePulseOverlay(isDark: colorScheme == .dark)
                    }
                } else {
                    // fill 模式的图片会超出提议尺寸；先固定到卡片尺寸并裁切，
                    // 避免内容溢出盖住标题或与上下相邻标签重叠。
                    RemoteImage(url: tag.thumbUrl, contentMode: .fill) {
                        (colorScheme == .dark ? Color(hex: 0x2B2B30) : Color(hex: 0xE7E7EC))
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
