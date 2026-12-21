import SwiftUI
import PexiovCore

/// 动态页（对应原版 `FeedScreen.kt`）：关注画师的新作时间线，卡片纵向排列。
/// 未登录提示登录；首次加载 / 失败重试 / 触底续页；受内容过滤与本地屏蔽影响。
@MainActor
struct FeedScreen: View {
    @ObservedObject var viewModel: FeedViewModel
    let onOpenDetail: (Illust) -> Void
    let onOpenUser: (Int64) -> Void
    var onOpenLogin: () -> Void = {}
    var onScrollOffset: (CGFloat) -> Void = { _ in }

    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @Environment(\.displayScale) private var displayScale

    private var owner: Int64 {
        auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
    }

    private var shownEntries: [FeedEntry] {
        (viewModel.page?.entries ?? []).filter { ContentFilter.visible($0.work) }
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            if owner <= 0 {
                VStack(spacing: 12) {
                    Text(I18n.t("登录后就能看到关注作者的新作喵"))
                        .font(.system(size: 14))
                        .foregroundStyle(colors.onSurfaceVariant)
                    FlatTextButton(text: I18n.t("登录")) {
                        onOpenLogin()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(20)
            } else {
                feed
            }
        }
        .task(id: owner) {
            viewModel.setOwner(owner)
            if owner > 0 {
                viewModel.ensureLoaded()
            }
        }
    }

    private var feed: some View {
        let entries = shownEntries
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ScrollOffsetReporter()
                LazyVStack(spacing: 14) {
                    if viewModel.failedOffset == 0 {
                        retryView
                    }
                    if viewModel.owner != owner || (viewModel.page == nil && viewModel.failedOffset == nil) {
                        ProgressView()
                            .padding(.vertical, 48)
                    }
                    ForEach(entries, id: \.work.id) { entry in
                        FeedCard(
                            entry: entry,
                            maxPixel: Int(max(1, metrics.contentWidth - 32) * displayScale),
                            onOpenDetail: onOpenDetail,
                            onOpenUser: onOpenUser
                        )
                    }
                    tail(entries: entries)
                }
                .padding(.horizontal, 16)
                .padding(.top, mainTopPadding(metrics))
                .padding(.bottom, mainBottomPadding(metrics))
            }
        }
        .trackScrollOffset { onScrollOffset($0) }
        .refreshable {
            await viewModel.refreshAsync()
        }
    }

    private var retryView: some View {
        VStack(spacing: 8) {
            Text(I18n.t("动态加载失败"))
                .font(.system(size: 13))
                .foregroundStyle(colors.onSurfaceVariant)
            FlatTextButton(text: I18n.t("重试")) {
                viewModel.retry()
            }
        }
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func tail(entries: [FeedEntry]) -> some View {
        if let failure = viewModel.failedOffset {
            if failure > 0 {
                retryView
            }
        } else if viewModel.owner != owner || viewModel.page == nil || viewModel.loadingMore {
            ProgressView()
                .padding(.vertical, 18)
        } else if viewModel.refreshing {
            EmptyView()
        } else if let next = viewModel.page?.nextOffset {
            if viewModel.manualMore {
                FlatTextButton(text: I18n.t("加载更多")) {
                    viewModel.loadMore()
                }
                .padding(.vertical, 12)
            } else {
                ProgressView()
                    .padding(.vertical, 18)
                    .task(id: next) {
                        viewModel.loadMore()
                    }
            }
        } else {
            Text(entries.isEmpty ? I18n.t("暂时没看到新作，晚点再来喵") : I18n.t("新作都看完啦，歇歇眼睛喵"))
                .font(.system(size: 11))
                .foregroundStyle(colors.onSurfaceVariant)
                .padding(.vertical, 18)
        }
    }
}

@MainActor
private struct FeedCard: View {
    let entry: FeedEntry
    let maxPixel: Int
    let onOpenDetail: (Illust) -> Void
    let onOpenUser: (Int64) -> Void

    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.pexiovColors) private var colors

    private var work: Illust { entry.work }

    private var ratio: CGFloat {
        if work.width > 0, work.height > 0 {
            return min(max(CGFloat(work.width) / CGFloat(work.height), 0.6), 3.0)
        }
        return 1
    }

    private var dateText: String {
        guard !work.createDate.isEmpty else { return "" }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = formatter.date(from: work.createDate)
        if date == nil {
            formatter.formatOptions = [.withInternetDateTime]
            date = formatter.date(from: work.createDate)
        }
        if let date {
            return date.formatted(date: .abbreviated, time: .shortened)
        }
        return work.createDateLabel
    }

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Button {
                        Haptics.shared.impact(.light)
                        onOpenUser(work.userId)
                    } label: {
                        HStack(spacing: 10) {
                            FeedAvatar(url: entry.avatarUrl, name: work.userName)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(work.userName)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(colors.onSurface)
                                    .lineLimit(1)
                                if !dateText.isEmpty {
                                    Text(dateText)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(colors.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .padding(12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    FeedFavoriteButton(work: work)
                        .padding(.trailing, 4)
                }

                Button {
                    Haptics.shared.impact(.light)
                    onOpenDetail(work)
                } label: {
                    VStack(spacing: 0) {
                        RemoteImage(
                            url: settings.masterImage ? work.masterUrl : work.coverUrl,
                            contentMode: .fit,
                            maxPixel: maxPixel
                        ) {
                            colors.onSurfaceVariant.opacity(0.06)
                        }
                        .frame(maxWidth: .infinity)
                        .aspectRatio(ratio, contentMode: .fit)
                        .clipped()
                        .overlay(alignment: .topTrailing) {
                            if let label = work.pageLabel {
                                Text(label)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Color.black.opacity(0.5)))
                                    .padding(10)
                            }
                        }
                        Text(work.title.isEmpty ? "ID \(work.id)" : work.title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

@MainActor
private struct FeedAvatar: View {
    let url: String
    let name: String
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        ZStack {
            Circle().fill(colors.primaryContainer)
            Text(String(name.prefix(1)))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(colors.onPrimaryContainer)
            if !url.isEmpty {
                RemoteImage(url: url, contentMode: .fill) {
                    Color.clear
                }
                .frame(width: 40, height: 40)
                .clipShape(Circle())
            }
        }
        .frame(width: 40, height: 40)
        .clipShape(Circle())
    }
}

@MainActor
private struct FeedFavoriteButton: View {
    let work: Illust
    @ObservedObject private var favorites = FavoritesStore.shared
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        let starred = favorites.contains(work.id)
        Image(systemName: starred ? "heart.fill" : "heart")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(starred ? colors.primary : colors.onSurfaceVariant)
            .frame(width: 44, height: 44)
            .contentShape(Circle())
            .onTapGesture {
                Haptics.shared.impact(.light)
                favorites.toggle(work)
            }
            .onLongPressGesture(minimumDuration: 0.45) {
                Haptics.shared.impact(.medium)
                favorites.edit(work)
            }
            .accessibilityLabel(starred ? I18n.t("取消星标") : I18n.t("加星标"))
    }
}
