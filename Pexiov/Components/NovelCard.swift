import SwiftUI
import PexiovCore

/// 小说列表项：封面 + 标题 + 作者 / 字数 / 收藏 + 标签（对应原版 `NovelCard.kt`）。
@MainActor
struct NovelCard: View {
    let novel: Novel
    let onClick: () -> Void

    @Environment(\.pexiovColors) private var colors

    private var metaText: String {
        var text = novel.userName
        if !novel.charLabel.isEmpty { text += " · \(novel.charLabel)" }
        if novel.bookmarkCount > 0 { text += I18n.f(" · {0} 收藏", String(describing: formatCount(novel.bookmarkCount))) }
        return text
    }

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            onClick()
        } label: {
            NexioCard(cornerRadius: 20, padding: 12) {
                HStack(alignment: .top, spacing: 12) {
                    if !novel.coverUrl.isEmpty {
                        RemoteImage(url: novel.coverUrl, contentMode: .fill) {
                            colors.surfaceVariant
                        }
                        .frame(width: 64, height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        Text(I18n.t("小说"))
                            .font(.system(size: 11))
                            .foregroundStyle(Color.gray)
                            .frame(width: 64, height: 88)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.surfaceVariant))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(novel.title)
                            .font(.system(size: 15))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(metaText)
                            .font(.system(size: 10.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(1)
                        if !novel.tags.isEmpty {
                            Text(novel.tags.prefix(4).map { "#\($0)" }.joined(separator: "  "))
                                .font(.system(size: 10.5))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(1)
                        }
                        if !novel.description.isEmpty {
                            Text(novel.description)
                                .font(.system(size: 10.5))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
