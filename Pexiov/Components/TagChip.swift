import SwiftUI
import PexiovCore

/// 标签胶囊（对应原版 `TagChip.kt`）：整颗可点，可带译文小字与作品数。
/// 浅色模式用比白卡片略深一档的淡灰底，深色模式用 surfaceContainer。
@MainActor
struct TagChip: View {
    let tag: String
    var count: Int = 0
    var translation: String = ""
    var selected: Bool = false
    let action: () -> Void

    @Environment(\.pexiovColors) private var colors
    @Environment(\.colorScheme) private var colorScheme

    private var shownTranslation: String {
        let trimmed = translation.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == tag ? "" : trimmed
    }

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            HStack(spacing: 4) {
                Text("#\(tag)")
                    .font(.system(size: 12))
                    .foregroundStyle(selected ? colors.primary : colors.onSurface)
                    .lineLimit(1)
                if count > 0 {
                    Text(formatCount(count))
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                }
                if !shownTranslation.isEmpty {
                    Text(shownTranslation)
                        .font(.system(size: 10))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(Capsule(style: .continuous).fill(pillColor))
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(shownTranslation.isEmpty ? "#\(tag)" : "#\(tag) \(shownTranslation)")
    }

    private var pillColor: Color {
        if selected { return colors.primary.opacity(0.14) }
        return colorScheme == .dark ? colors.surfaceContainer : Color(hex: 0xF0F0F3)
    }
}
