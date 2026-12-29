import SwiftUI
import PexiovCore

/// 系列目录（对应原版 `SeriesScreen.kt`）：漫画 / 小说章节列表、追更开关、最新篇入口。
@MainActor
struct SeriesScreen: View {
    let ref: SeriesRef
    let onBack: () -> Void
    let onOpenDetail: (Illust) -> Void
    let onOpenNovel: (Novel) -> Void

    @ObservedObject private var store = SeriesStore.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.pexiovColors) private var colors
    @State private var page: SeriesPage?
    @State private var loading = false
    @State private var problem: String?
    @State private var scrollOffset: CGFloat = 0

    private var owner: Int64 { store.currentOwner }
    private var filter: SeriesFilter { SeriesFilter.current }
    private var kindTitle: String { ref.novel ? L10n.feedNovelSeries : L10n.seriesMangaSeries }

    private var signature: String {
        "\(owner)|\(ref.key)|\(settings.r18Enabled)|\(settings.r18gEnabled)|\(settings.showAi)|\(mutes.rules.encode())"
    }

    private var entry: SeriesEntry? {
        guard owner > 0 else { return nil }
        return store.entries["\(owner)/\(ref.key)"]
    }

    private var rows: [SeriesChapter] {
        page?.chapters ?? []
    }

    private var readIds: Set<Int64> {
        entry?.read ?? []
    }

    private var followed: Bool {
        entry?.followed == true
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ScrollOffsetReporter()
                    if owner <= 0 {
                        SeriesCaption(text: L10n.seriesSignInToPixivFrom)
                            .padding(.top, 24)
                    } else {
                        intro
                        ForEach(rows, id: \.summary.id) { chapter in
                            SeriesChapterRow(chapter: chapter, read: readIds.contains(chapter.summary.id)) {
                                open(chapter)
                            }
                        }
                        footer
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: kindTitle,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: onBack
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: signature) {
            await reload()
        }
    }

    @ViewBuilder
    private var intro: some View {
        let displayTitle = (page?.ref ?? ref).title
        let title = displayTitle.isEmpty ? "\(kindTitle) #\(ref.id)" : displayTitle
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(2)
            if let page {
                let count = page.total > 0 ? "\(rows.count) / \(page.total)" : "\(rows.count)"
                let unread = rows.filter { !readIds.contains($0.summary.id) }.count
                SeriesCaption(text: L10n.seriesShowingUnreadTrackedOnThis(String(describing: count), String(describing: unread)))
            }
            HStack(spacing: 10) {
                if followed || page != nil {
                    FlatTextButton(text: followed ? L10n.seriesUnfollowSeries : L10n.seriesFollowSeries) {
                        if followed {
                            store.unfollow(account: owner, ref: ref)
                        } else if let page {
                            store.follow(account: owner, page: page)
                        }
                    }
                }
                if let latest = page?.latest {
                    FlatTextButton(text: readIds.contains(latest.summary.id) ? L10n.seriesRereadLatestChapter : L10n.seriesReadLatestChapter) {
                        open(latest)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if loading {
                SeriesCaption(text: L10n.commonLoading)
            } else if let problem {
                SeriesCaption(text: problem)
                FlatTextButton(text: L10n.commonRetry, fullWidth: true) {
                    Task {
                        if page == nil {
                            await reload()
                        } else {
                            await loadMore()
                        }
                    }
                }
            } else if page?.nextUrl != nil {
                if rows.isEmpty {
                    SeriesCaption(text: L10n.seriesNoWorksToShowOn)
                }
                FlatTextButton(text: L10n.commonLoadMore, fullWidth: true) {
                    Task { await loadMore() }
                }
            } else if rows.isEmpty {
                SeriesCaption(text: L10n.seriesNoWorksToShowCheck)
            } else {
                SeriesCaption(text: L10n.seriesThatSTheLastPage)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private func reload() async {
        guard owner > 0 else {
            page = nil
            loading = false
            problem = nil
            return
        }
        let account = owner
        let activeFilter = filter
        page = nil
        loading = true
        problem = nil
        do {
            let result = try await SeriesService.shared.load(
                account: account,
                ref: ref,
                filter: activeFilter,
                cursor: nil
            )
            guard account == store.currentOwner, activeFilter == SeriesFilter.current else { return }
            page = result
            store.refresh(account: account, page: result)
        } catch is CancellationError {
            return
        } catch {
            guard account == store.currentOwner else { return }
            problem = seriesError(error)
        }
        loading = false
    }

    private func loadMore() async {
        guard owner > 0, !loading, let current = page, current.nextUrl != nil else { return }
        let account = owner
        let activeFilter = filter
        loading = true
        problem = nil
        do {
            let result = try await SeriesService.shared.load(
                account: account,
                ref: current.ref,
                filter: activeFilter,
                cursor: current.nextUrl
            )
            guard account == store.currentOwner, activeFilter == SeriesFilter.current else { return }
            let merged = try current.append(result)
            page = merged
            store.refresh(account: account, page: merged)
        } catch is CancellationError {
            return
        } catch {
            guard account == store.currentOwner else { return }
            problem = seriesError(error)
        }
        loading = false
    }

    private func open(_ chapter: SeriesChapter) {
        guard owner == store.currentOwner, filter == SeriesFilter.current else { return }
        if let illust = chapter.illust {
            onOpenDetail(illust)
        } else if let novel = chapter.novel {
            onOpenNovel(novel)
        }
    }
}

/// 追更架（对应原版 `SeriesShelfScreen`）：已追更系列的未读排序与手动检查更新。
@MainActor
struct SeriesShelfScreen: View {
    let onBack: () -> Void
    let onOpenSeries: (SeriesRef) -> Void

    @ObservedObject private var store = SeriesStore.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.pexiovColors) private var colors
    @State private var scrollOffset: CGFloat = 0

    private var owner: Int64 { store.currentOwner }
    private var filter: SeriesFilter { SeriesFilter.current }

    private var signature: String {
        "\(owner)|\(settings.r18Enabled)|\(settings.r18gEnabled)|\(settings.showAi)|\(mutes.rules.encode())"
    }

    private var rows: [SeriesEntry] {
        SeriesLibrary.shelf(items: Array(store.entries.values), owner: owner, filter: filter)
    }

    var body: some View {
        ZStack(alignment: .top) {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ScrollOffsetReporter()
                    if owner <= 0 {
                        SeriesCaption(text: L10n.seriesSignInToPixivFrom)
                            .padding(.top, 24)
                    } else if store.storageFailed {
                        SeriesCaption(text: L10n.seriesCouldnTAccessSeriesTracking)
                        FlatTextButton(text: L10n.commonRetry, fullWidth: true) {
                            store.retryStorage()
                        }
                    } else if rows.isEmpty {
                        SeriesCaption(text: L10n.feedYourShelfIsEmptyFollow)
                            .padding(.top, 24)
                    } else {
                        summary
                        ForEach(rows, id: \.key) { row in
                            shelfRow(row)
                        }
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, DetailLayout.contentTopPadding(showLargeTitle: false, hasOverlayBar: true))
            }
            .trackScrollOffset { scrollOffset = $0 }

            DetailTopBar(
                title: L10n.seriesFollowedSeries,
                showLargeTitle: false,
                scrollOffset: scrollOffset,
                onBack: onBack
            )
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .task(id: signature) {
            let currentRows = rows
            if owner > 0, !currentRows.isEmpty {
                await store.checkUpdates()
            }
        }
    }

    @ViewBuilder
    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            SeriesCaption(text: L10n.seriesLatestChapterUnreadUnreadFirst(String(describing: rows.filter(\.unread).count), String(describing: rows.count)))
            if store.busy {
                SeriesCaption(text: L10n.seriesLetMeCheckForNew)
            } else {
                let hasIssues = rows.contains { store.issues[$0.key] != nil }
                FlatTextButton(text: hasIssues ? L10n.seriesCheckAgain : L10n.commonCheckForUpdates, fullWidth: true) {
                    Task { await store.checkUpdates() }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func shelfRow(_ row: SeriesEntry) -> some View {
        let kind = row.ref.novel ? L10n.commonNovel : L10n.commonManga
        let status: String = {
            guard row.latest != nil else { return L10n.seriesLatestChapterUnavailable }
            return row.unread ? L10n.feedLatestChapterUnread : L10n.feedLatestChapterRead
        }()
        let date = String((row.latest?.date ?? "").prefix(10))
        Button {
            Haptics.shared.impact(.light)
            onOpenSeries(row.ref)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                SeriesCaption(text: "\(kind)  ·  \(status)  \(date)", highlight: row.unread)
                Text(row.ref.title.isEmpty ? "\(kind) #\(row.ref.id)" : row.ref.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if let latest = row.latest {
                    SeriesCaption(text: latest.title.isEmpty ? "#\(latest.id)" : latest.title)
                }
                if let issue = store.issues[row.key] {
                    SeriesCaption(text: L10n.seriesICouldnTRefreshThis)
                    SeriesCaption(text: issue)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(colors.surfaceVariant.opacity(0.35))
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

@MainActor
private struct SeriesChapterRow: View {
    let chapter: SeriesChapter
    let read: Bool
    let onClick: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        let illust = chapter.illust
        let novel = chapter.novel
        let cover = novel?.coverUrl ?? illust?.coverUrl ?? ""
        Button {
            Haptics.shared.impact(.light)
            onClick()
        } label: {
            HStack(spacing: 12) {
                if !cover.isEmpty {
                    RemoteImage(url: cover, contentMode: .fill) {
                        colors.surfaceVariant
                    }
                    .frame(width: 58, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 5) {
                    let size = novel?.charLabel ?? illust?.pageLabel ?? ""
                    let date = String(chapter.summary.date.prefix(10))
                    let meta = [read ? L10n.seriesRead : L10n.seriesUnread, date, size].filter { !$0.isEmpty }.joined(separator: "  ·  ")
                    SeriesCaption(text: meta, highlight: !read)
                    Text(chapter.summary.title.isEmpty ? "#\(chapter.summary.id)" : chapter.summary.title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    let author = novel?.userName ?? illust?.userName ?? ""
                    if !author.isEmpty {
                        SeriesCaption(text: author)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(colors.surfaceVariant.opacity(0.35))
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

@MainActor
private struct SeriesCaption: View {
    let text: String
    var highlight: Bool = false

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(highlight ? colors.primary : colors.onSurfaceVariant)
            .lineLimit(3)
            .multilineTextAlignment(.leading)
    }
}
