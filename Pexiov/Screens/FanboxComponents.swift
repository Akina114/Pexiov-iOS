import SwiftUI
import UIKit
import PexiovCore

// MARK: - FANBOX 基础组件（参考上游 FanboxComponents.kt / FanboxLabels.kt）

/// FANBOX 图片统一带 fanbox.cc 的 Referer。
@MainActor
struct FanboxImage: View {
    let url: String
    var contentMode: ContentMode = .fill
    var maxPixel: Int? = nil

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        RemoteImage(
            url: url,
            contentMode: contentMode,
            maxPixel: maxPixel,
            referer: FanboxService.imageReferer
        ) {
            colors.surfaceContainer
        }
    }
}

func fanboxCategoryLabel(_ category: String) -> String {
    switch category {
    case "illustrations": return L10n.commonIllustration
    case "manga": return L10n.commonManga
    case "novels": return L10n.commonNovel
    case "vtuber": return L10n.fanboxVtuber
    case "youtuber_or_streamer": return L10n.fanboxYoutuberStreamer
    case "three_d": return "3D"
    case "games": return L10n.fanboxGames
    case "software_or_hardware": return L10n.fanboxSoftwareHardware
    case "music": return L10n.fanboxMusic
    case "audibles": return L10n.fanboxAudioWorks
    case "singer_or_voice_actor": return L10n.fanboxVoiceActorSinger
    case "merch_or_handmade": return L10n.fanboxMerchHandmade
    case "cosplay": return "cosplay"
    case "movies_or_anime": return L10n.fanboxMoviesAnime
    case "art_or_painting_or_photography": return L10n.fanboxPaintingPhotographyArt
    case "other": return L10n.fanboxOther
    default: return ""
    }
}

@MainActor
private enum FanboxDateFormatters {
    static let isoFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    static let isoPlain: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
}

@MainActor
func fanboxDateLabel(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }
    guard let date = FanboxDateFormatters.isoFractional.date(from: trimmed)
        ?? FanboxDateFormatters.isoPlain.date(from: trimmed) else {
        return String(trimmed.prefix(10))
    }
    return AppFormat.dateTime(date)
}

func fanboxFeeLabel(_ feeRequired: Int, restricted: Bool) -> String {
    if feeRequired > 0 {
        return "¥\(feeRequired) · \(L10n.fanboxMembersOnly)"
    }
    if restricted { return L10n.fanboxMembersOnly }
    return L10n.fanboxFree
}

func fanboxFeeLabel(_ post: FanboxPost) -> String {
    fanboxFeeLabel(post.feeRequired, restricted: post.isRestricted)
}

/// 是要翻的文字才算：太短、纯数字符号或纯链接跳过。
func fanboxTranslatable(_ text: String) -> Bool {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.count < 2 { return false }
    if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") { return false }
    return trimmed.contains { $0.isLetter }
}

func fanboxHostLabel(_ urlString: String) -> String {
    guard let host = URL(string: urlString)?.host else { return urlString }
    let trimmed = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    return trimmed.isEmpty ? urlString : trimmed
}

@MainActor
func openFanboxExternal(_ urlString: String) {
    guard let url = URL(string: urlString), WebBrowserPolicy.isWebURL(url) else { return }
    WebBrowserPolicy.openExternal(url)
}

/// FANBOX 流式芯片布局：显式按屏幕宽度限宽，避免竖向 ScrollView 中测量出无限宽。
@MainActor
struct FanboxChipFlow<Content: View>: View {
    let horizontalInset: CGFloat
    @ViewBuilder let content: () -> Content

    @Environment(\.pexMetrics) private var metrics

    var body: some View {
        ChipFlowLayout(spacing: 8, maxWidth: max(140, metrics.width - horizontalInset)) {
            content()
        }
    }
}

/// FANBOX 胶囊按钮（标签 / 排序 / 翻译切换）。
@MainActor
struct FanboxChip: View {
    let text: String
    var selected: Bool = false
    let action: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Button {
            Haptics.shared.impact(.light)
            action()
        } label: {
            Text(text)
                .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? colors.primary : colors.onSurface)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule(style: .continuous)
                        .fill(selected ? colors.primary.opacity(0.16) : colors.onSurface.opacity(0.07))
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// FANBOX 列表尾部：加载更多 / 加载中 / 失败重试 / 到底。
@MainActor
struct FanboxListTail: View {
    let loadingMore: Bool
    let endReached: Bool
    let endText: String
    let error: String?
    let onMore: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        VStack(spacing: 8) {
            if loadingMore {
                ProgressView()
                    .tint(colors.onSurfaceVariant)
                Text(L10n.commonLoading2)
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
            } else if let error {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                FlatTextButton(text: L10n.commonRetry) {
                    onMore()
                }
            } else if endReached {
                Text(endText)
                    .font(.system(size: 11))
                    .foregroundStyle(colors.onSurfaceVariant)
            } else {
                FlatTextButton(text: L10n.commonLoadMore) {
                    onMore()
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }
}

@MainActor
struct FanboxPostCard: View {
    let post: FanboxPost
    let onTap: () -> Void

    @Environment(\.pexiovColors) private var colors
    @Environment(\.pexMetrics) private var metrics

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if !post.coverImageUrl.isEmpty {
                    FanboxImage(url: post.coverImageUrl, maxPixel: 900)
                        .frame(width: max(1, metrics.width - 32), height: 188)
                        .clipped()
                        .overlay(alignment: .topLeading) {
                            if post.isPinned {
                                Text(L10n.fanboxPinned)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(colors.onPrimary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Capsule(style: .continuous).fill(colors.primary.opacity(0.9)))
                                    .padding(10)
                            }
                        }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(post.displayTitle)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(2)
                    if !post.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(post.excerpt.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(.system(size: 13))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(2)
                    }
                    let meta = [
                        fanboxDateLabel(post.publishedAt),
                        fanboxFeeLabel(post),
                        "♥ \(post.likeCount)",
                        "💬 \(post.commentCount)",
                    ].filter { !$0.isEmpty }.joined(separator: " · ")
                    Text(meta)
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                    if !post.tags.isEmpty {
                        Text(post.tags.map { "#\($0)" }.joined(separator: "  "))
                            .font(.system(size: 11))
                            .foregroundStyle(colors.primary)
                            .lineLimit(1)
                    }
                }
                .padding(14)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            Haptics.shared.impact(.light)
            onTap()
        }
    }
}

@MainActor
struct FanboxCreatorTile: View {
    let creator: FanboxCreator
    let onTap: () -> Void

    @Environment(\.pexiovColors) private var colors
    @Environment(\.pexMetrics) private var metrics

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if !creator.coverImageUrl.isEmpty {
                    FanboxImage(url: creator.coverImageUrl, maxPixel: 900)
                        .frame(width: max(1, metrics.width - 32), height: 112)
                        .clipped()
                }
                HStack(spacing: 10) {
                    FanboxImage(url: creator.iconUrl, maxPixel: 160)
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(creator.name)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(1)
                            let category = fanboxCategoryLabel(creator.category)
                            if !category.isEmpty {
                                Text(category)
                                    .font(.system(size: 11))
                                    .foregroundStyle(colors.primary)
                                    .lineLimit(1)
                            }
                        }
                        Text("@\(creator.creatorId)")
                            .font(.system(size: 11))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                if !creator.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(creator.description.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.system(size: 12.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(2)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 14)
                }
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            Haptics.shared.impact(.light)
            onTap()
        }
    }
}

@MainActor
struct FanboxCreatorRow: View {
    let creator: FanboxCreator
    let onTap: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 12) {
            HStack(spacing: 10) {
                FanboxImage(url: creator.iconUrl, maxPixel: 160)
                    .frame(width: 42, height: 42)
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(creator.name)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(1)
                        let category = fanboxCategoryLabel(creator.category)
                        if !category.isEmpty {
                            Text(category)
                                .font(.system(size: 11))
                                .foregroundStyle(colors.primary)
                                .lineLimit(1)
                        }
                    }
                    Text("@\(creator.creatorId)")
                        .font(.system(size: 11))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                    if !creator.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(creator.description.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            Haptics.shared.impact(.light)
            onTap()
        }
    }
}

@MainActor
struct FanboxPlanCard: View {
    let plan: FanboxPlan
    let onTap: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(plan.displayTitle)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("¥\(plan.fee) / \(L10n.fanboxMonth)")
                        .font(.system(size: 12))
                        .foregroundStyle(colors.primary)
                        .lineLimit(1)
                }
                if !plan.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(plan.description.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(4)
                }
                Text("\(L10n.fanboxJoinSubscribe) →")
                    .font(.system(size: 11))
                    .foregroundStyle(colors.primary)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            Haptics.shared.impact(.light)
            onTap()
        }
    }
}

@MainActor
struct FanboxCreatorHeader: View {
    let creator: FanboxCreator
    let onOpenLink: (String) -> Void

    @Environment(\.pexiovColors) private var colors
    @Environment(\.pexMetrics) private var metrics

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if !creator.coverImageUrl.isEmpty {
                    FanboxImage(url: creator.coverImageUrl, maxPixel: 1200)
                        .frame(width: max(1, metrics.width - 32), height: 178)
                        .clipped()
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        FanboxImage(url: creator.iconUrl, maxPixel: 200)
                            .frame(width: 56, height: 56)
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(creator.name)
                                .font(.system(size: 21, weight: .medium))
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(2)
                            let category = fanboxCategoryLabel(creator.category)
                            Text(["@\(creator.creatorId)", category].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.system(size: 11))
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(1)
                        }
                    }
                    if !creator.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(creator.description.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(.system(size: 13))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if !creator.profileLinks.isEmpty {
                        FanboxChipFlow(horizontalInset: 60) {
                            ForEach(creator.profileLinks, id: \.self) { link in
                                FanboxChip(text: "🔗 \(fanboxHostLabel(link))") {
                                    onOpenLink(link)
                                }
                            }
                        }
                    }
                }
                .padding(14)
            }
        }
    }
}
