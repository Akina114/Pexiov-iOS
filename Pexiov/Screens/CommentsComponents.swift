import SwiftUI
import PexiovCore

// MARK: - 评论行

@MainActor
struct CommentRowView: View {
    let comment: WorkComment
    var isReply: Bool = false
    var deleteDisabled: Bool = false
    var onOpenUser: ((Int64) -> Void)? = nil
    var onReply: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil

    @Environment(\.pexiovColors) private var colors
    @ObservedObject private var auth = AuthManager.shared

    private var canDelete: Bool {
        comment.editable && auth.userId > 0 && comment.userId == auth.userId
    }

    private var dateLabel: String {
        let text = comment.date.replacingOccurrences(of: "T", with: " ")
        return text.count > 16 ? String(text.prefix(16)) : text
    }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Button {
                if comment.userId > 0 { onOpenUser?(comment.userId) }
            } label: {
                avatar
            }
            .buttonStyle(.plain)
            .disabled(onOpenUser == nil || comment.userId <= 0)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(comment.displayName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                    if let replyTo = comment.replyToName, !replyTo.isEmpty {
                        Text(L10n.commentReplyTo(replyTo))
                            .font(.system(size: 11))
                            .foregroundStyle(colors.primary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if !dateLabel.isEmpty {
                        Text(dateLabel)
                            .font(.system(size: 10))
                            .foregroundStyle(colors.onSurfaceVariant.opacity(0.8))
                            .lineLimit(1)
                    }
                }
                if let stampId = comment.stampId, !stampId.isEmpty,
                   let stampURL = CommentParsers.stampURL(stampId) {
                    RemoteImage(url: stampURL, contentMode: .fit, maxPixel: isReply ? 260 : 320) {
                        ProgressView().scaleEffect(0.6)
                    }
                    .frame(width: isReply ? 72 : 96, height: isReply ? 72 : 96)
                } else if !comment.text.isEmpty {
                    Text(comment.text)
                        .font(.system(size: isReply ? 12.5 : 13))
                        .foregroundStyle(colors.onSurface)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if onReply != nil || canDelete {
                    HStack(spacing: 14) {
                        if let onReply {
                            Button(L10n.commentReply) {
                                Haptics.shared.impact(.light)
                                onReply()
                            }
                        }
                        if canDelete, let onDelete {
                            Button(deleteDisabled ? L10n.commentDeleting : L10n.commentDelete) {
                                Haptics.shared.impact(.light)
                                onDelete()
                            }
                            .foregroundStyle(colors.error)
                            .disabled(deleteDisabled)
                        }
                    }
                    .font(.system(size: 11.5, weight: .medium))
                    .buttonStyle(.plain)
                    .foregroundStyle(colors.primary)
                }
            }
        }
    }

    @ViewBuilder
    private var avatar: some View {
        let size: CGFloat = isReply ? 26 : 34
        ZStack {
            Circle().fill(colors.surfaceVariant)
            Text(String(comment.displayName.prefix(1)))
                .font(.system(size: isReply ? 11 : 13, weight: .semibold))
                .foregroundStyle(colors.onSurfaceVariant)
            if !comment.avatarUrl.isEmpty {
                RemoteImage(url: comment.avatarUrl, contentMode: .fill) {
                    Color.clear
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}
