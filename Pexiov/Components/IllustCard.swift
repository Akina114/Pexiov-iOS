import SwiftUI
import PexiovCore

/// 列表卡片（对应原版 `IllustCard.kt`）：实色 Card + 缩略图 + 名次 / 标题 / 作者 / 标签 / 数据。
@MainActor
struct IllustCard: View {
    let illust: Illust
    var showRank: Bool = true
    var showBookmarks: Bool = false
    var selectionMode: Bool = false
    var isSelected: Bool = false
    var onLongPress: (() -> Void)? = nil
    var onClick: () -> Void = {}

    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.pexiovColors) private var colors
    @Environment(\.pexiovTransitionNamespace) private var zoomNamespace
    @Environment(\.pexiovZoomContext) private var zoomContext
    @Environment(\.displayScale) private var displayScale
    @State private var longPressFiredAt: Date?

    private static let thumbWidth: CGFloat = 76
    private static let thumbMinHeight: CGFloat = 84
    private static let thumbMaxHeight: CGFloat = 132

    private var thumbHeight: CGFloat {
        let ratio: CGFloat
        if illust.width > 0 && illust.height > 0 {
            ratio = CGFloat(illust.width) / CGFloat(illust.height)
        } else {
            ratio = 0.75
        }
        return min(max(Self.thumbWidth / ratio, Self.thumbMinHeight), Self.thumbMaxHeight)
    }

    private var imageURL: String {
        settings.masterImage ? illust.masterUrl : illust.thumbUrl
    }

    private var metaText: String {
        var parts: [String] = []
        if showBookmarks && illust.bookmarkCount > 0 {
            parts.append(I18n.f("{0} 收藏", String(describing: formatCount(illust.bookmarkCount))))
        }
        if illust.viewCount > 0 {
            parts.append(I18n.f("{0} 浏览", String(describing: illust.viewCount)))
        }
        if illust.width > 0 && illust.height > 0 {
            parts.append("\(illust.width)×\(illust.height)")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 12) {
            HStack(alignment: .center, spacing: 12) {
                RemoteImage(
                    url: imageURL,
                    contentMode: .fill,
                    maxPixel: Int(max(Self.thumbWidth, Self.thumbMaxHeight) * displayScale)
                ) {
                    colors.surfaceVariant
                }
                .frame(width: Self.thumbWidth, height: thumbHeight)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if showRank {
                            Text("#\(illust.rank)")
                                .font(.system(size: 16))
                                .foregroundStyle(illust.rank <= 3 ? colors.primary : colors.onSurfaceVariant)
                                .lineLimit(1)
                        }
                        Text(illust.title)
                            .font(.system(size: 14))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    Text(illust.userName)
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        ForEach(Array(illust.tags.prefix(2).enumerated()), id: \.offset) { _, tag in
                            Text("#\(tag)")
                                .font(.system(size: 10))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(1)
                        }
                    }
                    Text(metaText)
                        .font(.system(size: 10))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .overlay(alignment: .topLeading) {
            if selectionMode {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(isSelected ? colors.primary : Color.white)
                    .background(Circle().fill(Color.black.opacity(0.36)))
                    .padding(8)
            }
        }
        .overlay {
            if selectionMode && !isSelected {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.black.opacity(0.20))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(selectionMode && isSelected ? colors.primary : Color.clear, lineWidth: 2)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityAddTraits(.isButton)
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
        .zoomTransitionSource(
            id: ZoomContext.sourceID(context: zoomContext, illustId: illust.id),
            namespace: zoomNamespace
        )
    }
}
