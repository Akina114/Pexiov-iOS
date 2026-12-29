import SwiftUI
import PexiovCore

/// 动态页（对应原版 `FeedScreen.kt`）：关注者 / 追更列表 / 好P友 / 最新。
/// 好P友与最新再分插画·漫画 / 小说；列数可在动态设置里调 1–4。
@MainActor
struct FeedScreen: View {
    @ObservedObject var viewModel: FeedViewModel
    let onOpenDetail: (Illust) -> Void
    let onOpenUser: (Int64) -> Void
    var onOpenNovel: (Novel) -> Void = { _ in }
    var onOpenSeries: (SeriesRef) -> Void = { _ in }
    var onOpenLogin: () -> Void = {}
    var onScrollOffset: (CGFloat) -> Void = { _ in }

    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @ObservedObject private var material = AppMaterialSettings.shared
    @ObservedObject private var series = SeriesStore.shared
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @Environment(\.displayScale) private var displayScale

    @StateObject private var selection = MultiSelectState()

    private var owner: Int64 {
        #if DEBUG
        if UserDefaults.standard.object(forKey: "pexiovFeedOwner") != nil {
            return Int64(UserDefaults.standard.integer(forKey: "pexiovFeedOwner"))
        }
        #endif
        return auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
    }

    private var tabs: [(id: Int, title: String)] {
        var out: [(Int, String)] = [(0, L10n.feedFollowing)]
        if settings.feedShowShelf { out.append((1, L10n.feedFollowList)) }
        if settings.feedShowUsers { out.append((2, L10n.feedMypixiv)) }
        if settings.feedShowNew { out.append((3, L10n.fanboxNewest)) }
        return out
    }

    private var selectedTabIndex: Int {
        tabs.firstIndex(where: { $0.id == viewModel.tab }) ?? 0
    }

    private var shownEntries: [FeedEntry] {
        (viewModel.page?.entries ?? []).filter { ContentFilter.visible($0.work) }
    }

    private var shownMypixivWorks: [Illust] { ContentFilter.visible(viewModel.mypixivWorks) }
    private var shownNewWorks: [Illust] { ContentFilter.visible(viewModel.newWorks) }
    private var shownMypixivNovels: [Novel] {
        viewModel.mypixivNovels.filter { ContentFilter.visible($0) }
    }
    private var shownNewNovels: [Novel] {
        viewModel.newNovels.filter { ContentFilter.visible($0) }
    }
    private var shownFollowNovels: [Novel] {
        viewModel.followNovels.filter { ContentFilter.visible($0) }
    }

    private var multiSelectItems: [Illust] {
        switch viewModel.tab {
        case 0: return viewModel.followTab == 0 ? shownEntries.map(\.work) : []
        case 2: return viewModel.mypixivTab == 0 ? shownMypixivWorks : []
        case 3: return viewModel.newTab == 0 ? shownNewWorks : []
        default: return []
        }
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            if owner <= 0 {
                VStack(spacing: 12) {
                    Text(L10n.feedSignInToSeeNew)
                        .font(.system(size: 14))
                        .foregroundStyle(colors.onSurfaceVariant)
                    FlatTextButton(text: L10n.commonSignIn2) {
                        onOpenLogin()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(20)
            } else {
                tabContent
            }
        }
        .task(id: owner) {
            viewModel.setOwner(owner)
            if owner > 0 {
                viewModel.selectTab(0)
                viewModel.ensureLoaded()
                #if DEBUG
                if UserDefaults.standard.object(forKey: "pexiovFeedTab") != nil {
                    viewModel.selectTab(UserDefaults.standard.integer(forKey: "pexiovFeedTab"))
                }
                #endif
            }
        }
        .onChange(of: settings.feedShowShelf) { _, _ in normalizeTab() }
        .onChange(of: settings.feedShowUsers) { _, _ in normalizeTab() }
        .onChange(of: settings.feedShowNew) { _, _ in normalizeTab() }
        .onChange(of: viewModel.tab) { _, _ in selection.cancel() }
        .onChange(of: viewModel.followTab) { _, _ in selection.cancel() }
        .onChange(of: viewModel.mypixivTab) { _, _ in selection.cancel() }
        .onChange(of: viewModel.newTab) { _, _ in selection.cancel() }
        .overlay {
            if owner > 0, viewModel.tab != 1 {
                MultiSelectOverlay(
                    state: selection,
                    allItems: multiSelectItems,
                    favoriteTitle: L10n.commonBookmarks2,
                    onFavorite: { await MultiSelectActions.favorite($0) },
                    onDownload: { await MultiSelectActions.download($0) }
                )
            }
        }
    }

    private func normalizeTab() {
        guard !tabs.contains(where: { $0.id == viewModel.tab }) else { return }
        viewModel.selectTab(0)
    }

    private var feedHeader: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                NexioSegmentedControl(
                    options: tabs.map(\.title),
                    selectedIndex: selectedTabIndex,
                    selectOnPress: true,
                    surfaceAlpha: material.segmentedGlassAlpha,
                    onSelect: { index in
                        guard tabs.indices.contains(index) else { return }
                        viewModel.selectTab(tabs[index].id)
                    }
                )
                Menu {
                    Section(L10n.feedFeedTabs) {
                        feedToggleRow(L10n.feedFollowList, value: settings.feedShowShelf) {
                            settings.updateFeedShowShelf($0)
                        }
                        feedToggleRow(L10n.feedMypixiv, value: settings.feedShowUsers) {
                            settings.updateFeedShowUsers($0)
                        }
                        feedToggleRow(L10n.fanboxNewest, value: settings.feedShowNew) {
                            settings.updateFeedShowNew($0)
                        }
                    }
                    Menu(L10n.feedFeedColumns) {
                        ForEach(1...4, id: \.self) { count in
                            Button {
                                Haptics.shared.impact(.light)
                                settings.updateFeedColumns(count)
                            } label: {
                                if settings.feedColumns == count {
                                    Label(feedColumnTitle(count), systemImage: "checkmark")
                                } else {
                                    Text(feedColumnTitle(count))
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: 42, height: 42)
                        .contentShape(Circle())
                }
                .pexiovGlass(Circle())
                .accessibilityLabel(L10n.feedFeedSettings)
            }

            if viewModel.tab == 0 {
                NexioSegmentedControl(
                    options: [L10n.feedIllustManga, L10n.commonNovel],
                    selectedIndex: viewModel.followTab,
                    selectOnPress: true,
                    surfaceAlpha: material.segmentedGlassAlpha,
                    onSelect: { index in
                        viewModel.selectFollowTab(index)
                    }
                )
            } else if viewModel.tab == 2 || viewModel.tab == 3 {
                let isMypixiv = viewModel.tab == 2
                NexioSegmentedControl(
                    options: [L10n.feedIllustManga, L10n.commonNovel],
                    selectedIndex: isMypixiv ? viewModel.mypixivTab : viewModel.newTab,
                    selectOnPress: true,
                    surfaceAlpha: material.segmentedGlassAlpha,
                    onSelect: { index in
                        if isMypixiv {
                            viewModel.selectMypixivTab(index)
                        } else {
                            viewModel.selectNewTab(index)
                        }
                    }
                )
            }
        }
        .padding(.top, mainTopPadding(metrics) + 4)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func feedToggleRow(_ title: String, value: Bool, onChange: @escaping (Bool) -> Void) -> some View {
        Button {
            Haptics.shared.impact(.light)
            onChange(!value)
        } label: {
            if value {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private func feedColumnTitle(_ count: Int) -> String {
        count == 1 ? L10n.feedSingleColumn : L10n.feedColumns(count)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch viewModel.tab {
        case 1: seriesShelf
        case 2: mypixivContent
        case 3: latestContent
        default: followingContent
        }
    }

    // MARK: - 关注者

    private var followingContent: some View {
        let entries = shownEntries
        let columns = settings.gridColumns
        let horizontal: CGFloat = 16
        let availWidth = max(1, metrics.contentWidth - horizontal * 2)
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ScrollOffsetReporter()
                feedHeader
                if viewModel.followTab == 1 {
                    novelSection(
                        novels: shownFollowNovels,
                        loading: viewModel.followNovelsLoading,
                        loadingMore: viewModel.followNovelsLoadingMore,
                        end: viewModel.followNovelsEnd,
                        loaded: viewModel.followNovelsLoaded,
                        error: viewModel.followNovelsError,
                        onRetry: { Task { await viewModel.refreshFollowNovelsAsync() } },
                        onLoadMore: { viewModel.loadMoreFollowNovels() }
                    )
                } else if viewModel.failedOffset == 0 {
                    retryView
                        .padding(.vertical, 24)
                } else if viewModel.owner != owner || (viewModel.page == nil && viewModel.failedOffset == nil) {
                    ProgressView().padding(.vertical, 48)
                } else if entries.isEmpty {
                    StateCard(text: L10n.feedNoNewWorksYetCheck)
                        .padding(.vertical, 24)
                } else if columns <= 1 {
                    LazyVStack(spacing: 14) {
                        ForEach(entries, id: \.work.id) { entry in
                            FeedCard(
                                entry: entry,
                                maxPixel: Int(max(1, metrics.contentWidth - 32) * displayScale),
                                selectionMode: selection.editing,
                                isSelected: selection.selectedIds.contains(entry.work.id),
                                onLongPress: { selection.begin($0) },
                                onSelect: { selection.toggle($0) },
                                onOpenDetail: onOpenDetail,
                                onOpenUser: onOpenUser
                            )
                        }
                        tail(entries: entries)
                    }
                } else {
                    MasonryGrid(
                        items: entries.map(\.work),
                        columns: columns,
                        availableWidth: availWidth,
                        spacing: 10,
                        rowScale: settings.gridRowScale
                    ) { illust in
                        IllustTile(
                            illust: illust,
                            selectionMode: selection.editing,
                            isSelected: selection.selectedIds.contains(illust.id),
                            onLongPress: { selection.begin(illust) }
                        ) {
                            if selection.editing {
                                selection.toggle(illust)
                            } else {
                                onOpenDetail(illust)
                            }
                        }
                            .onAppear {
                                if let index = entries.firstIndex(where: { $0.work.id == illust.id }),
                                   index >= entries.count - columns * 2 {
                                    viewModel.loadMore()
                                }
                            }
                    }
                    tail(entries: entries)
                }
            }
            .padding(.horizontal, horizontal)
            .padding(.bottom, mainBottomPadding(metrics))
        }
        .trackScrollOffset { onScrollOffset($0) }
        .refreshable { await viewModel.refreshAsync() }
    }

    private var retryView: some View {
        VStack(spacing: 8) {
            Text(viewModel.loadError ?? L10n.feedCouldnTLoadFeed)
                .font(.system(size: 13))
                .foregroundStyle(colors.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .lineLimit(3)
            FlatTextButton(text: L10n.commonRetry) {
                viewModel.retry()
            }
        }
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func tail(entries: [FeedEntry]) -> some View {
        if let failure = viewModel.failedOffset {
            if failure > 0 { retryView }
        } else if viewModel.page == nil {
            EmptyView()
        } else if viewModel.owner != owner || viewModel.loadingMore {
            ProgressView().padding(.vertical, 18)
        } else if viewModel.refreshing {
            EmptyView()
        } else if let next = viewModel.page?.nextOffset {
            if viewModel.manualMore {
                FlatTextButton(text: L10n.commonLoadMore) {
                    viewModel.loadMore()
                }
                .padding(.vertical, 12)
            } else {
                ProgressView()
                    .padding(.vertical, 18)
                    .task(id: next) { viewModel.loadMore() }
            }
        } else {
            Text(entries.isEmpty ? L10n.feedNoNewWorksYetCheck : L10n.feedYouReAllCaughtUp)
                .font(.system(size: 11))
                .foregroundStyle(colors.onSurfaceVariant)
                .padding(.vertical, 18)
        }
    }

    // MARK: - 好P友 / 最新

    private var mypixivContent: some View {
        let isNovel = viewModel.mypixivTab == 1
        let items = isNovel ? [] : shownMypixivWorks
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ScrollOffsetReporter()
                feedHeader
                if isNovel {
                    novelSection(
                        novels: shownMypixivNovels,
                        loading: viewModel.mypixivNovelsLoading,
                        loadingMore: viewModel.mypixivNovelsLoadingMore,
                        end: viewModel.mypixivNovelsEnd,
                        loaded: viewModel.mypixivNovelsLoaded,
                        error: viewModel.mypixivNovelsError,
                        onRetry: { Task { await viewModel.refreshMypixivNovelsAsync() } },
                        onLoadMore: { viewModel.loadMoreMypixiv() }
                    )
                } else {
                    workSection(
                        items: items,
                        loading: viewModel.mypixivWorksLoading,
                        loadingMore: viewModel.mypixivWorksLoadingMore,
                        end: viewModel.mypixivWorksEnd,
                        loaded: viewModel.mypixivWorksLoaded,
                        emptyText: L10n.feedMypixivFriendsHavenTPosted,
                        error: viewModel.mypixivWorksError,
                        onRetry: { Task { await viewModel.refreshMypixivWorksAsync() } },
                        onLoadMore: { viewModel.loadMoreMypixiv() }
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, mainBottomPadding(metrics))
        }
        .trackScrollOffset { onScrollOffset($0) }
        .refreshable { await viewModel.refreshCurrentAsync() }
    }

    private var latestContent: some View {
        let isNovel = viewModel.newTab == 1
        let items = isNovel ? [] : shownNewWorks
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ScrollOffsetReporter()
                feedHeader
                if isNovel {
                    novelSection(
                        novels: shownNewNovels,
                        loading: viewModel.newNovelsLoading,
                        loadingMore: viewModel.newNovelsLoadingMore,
                        end: viewModel.newNovelsEnd,
                        loaded: viewModel.newNovelsLoaded,
                        error: viewModel.newNovelsError,
                        onRetry: { Task { await viewModel.refreshNewNovelsAsync() } },
                        onLoadMore: { viewModel.loadMoreNew() }
                    )
                } else {
                    workSection(
                        items: items,
                        loading: viewModel.newWorksLoading,
                        loadingMore: viewModel.newWorksLoadingMore,
                        end: viewModel.newWorksEnd,
                        loaded: viewModel.newWorksLoaded,
                        emptyText: L10n.feedNoLatestWorksYet,
                        error: viewModel.newWorksError,
                        onRetry: { Task { await viewModel.refreshNewWorksAsync() } },
                        onLoadMore: { viewModel.loadMoreNew() }
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, mainBottomPadding(metrics))
        }
        .trackScrollOffset { onScrollOffset($0) }
        .refreshable { await viewModel.refreshCurrentAsync() }
    }

    @ViewBuilder
    private func workSection(
        items: [Illust],
        loading: Bool,
        loadingMore: Bool,
        end: Bool,
        loaded: Bool,
        emptyText: String,
        error: String? = nil,
        onRetry: (() -> Void)? = nil,
        onLoadMore: @escaping () -> Void
    ) -> some View {
        let columns = settings.gridColumns
        let availWidth = max(1, metrics.contentWidth - 32)
        if loading && items.isEmpty {
            SkeletonGrid(columns: max(columns, 1))
                .padding(.top, 8)
        } else if let error, items.isEmpty {
            VStack(spacing: 10) {
                StateCard(text: error)
                if let onRetry {
                    FlatTextButton(text: L10n.commonRetry, primary: true) {
                        onRetry()
                    }
                }
            }
            .padding(.vertical, 24)
        } else if items.isEmpty && loaded && error == nil {
            StateCard(text: emptyText).padding(.vertical, 24)
        } else if columns <= 1 {
            LazyVStack(spacing: 10) {
                if let error, let onRetry {
                    HStack(spacing: 8) {
                        Text(error)
                            .font(.system(size: 11.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(2)
                        FlatTextButton(text: L10n.commonRetry) { onRetry() }
                    }
                    .padding(.horizontal, 4)
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, illust in
                    IllustCard(
                        illust: illust,
                        selectionMode: selection.editing,
                        isSelected: selection.selectedIds.contains(illust.id),
                        onLongPress: { selection.begin(illust) }
                    ) {
                        if selection.editing {
                            selection.toggle(illust)
                        } else {
                            onOpenDetail(illust)
                        }
                    }
                        .onAppear {
                            if index >= items.count - 3 { onLoadMore() }
                        }
                }
            }
            .padding(.top, 8)
        } else {
            if let error, let onRetry {
                HStack(spacing: 8) {
                    Text(error)
                        .font(.system(size: 11.5))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(2)
                    FlatTextButton(text: L10n.commonRetry) { onRetry() }
                }
                .padding(.horizontal, 4)
                .padding(.top, 8)
            }
            MasonryGrid(
                items: items,
                columns: columns,
                availableWidth: availWidth,
                spacing: 10,
                rowScale: settings.gridRowScale
            ) { illust in
                IllustTile(
                    illust: illust,
                    selectionMode: selection.editing,
                    isSelected: selection.selectedIds.contains(illust.id),
                    onLongPress: { selection.begin(illust) }
                ) {
                    if selection.editing {
                        selection.toggle(illust)
                    } else {
                        onOpenDetail(illust)
                    }
                }
                    .onAppear {
                        if let index = items.firstIndex(where: { $0.id == illust.id }),
                           index >= items.count - columns * 2 {
                            onLoadMore()
                        }
                    }
            }
            .padding(.top, 8)
        }
        if error == nil || !items.isEmpty {
            FeedTail(loading: loadingMore, end: end, empty: items.isEmpty, onLoadMore: onLoadMore)
        }
    }

    @ViewBuilder
    private func novelSection(
        novels: [Novel],
        loading: Bool,
        loadingMore: Bool,
        end: Bool,
        loaded: Bool,
        error: String? = nil,
        onRetry: (() -> Void)? = nil,
        onLoadMore: @escaping () -> Void
    ) -> some View {
        if loading && novels.isEmpty {
            VStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { _ in TileSkeleton() }
            }
            .padding(.top, 8)
        } else if let error, novels.isEmpty {
            VStack(spacing: 10) {
                StateCard(text: error)
                if let onRetry {
                    FlatTextButton(text: L10n.commonRetry, primary: true) {
                        onRetry()
                    }
                }
            }
            .padding(.vertical, 24)
        } else if novels.isEmpty && loaded && error == nil {
            StateCard(text: L10n.feedNoNovelsYet).padding(.vertical, 24)
        } else {
            LazyVStack(spacing: 10) {
                if let error, let onRetry {
                    HStack(spacing: 8) {
                        Text(error)
                            .font(.system(size: 11.5))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(2)
                        FlatTextButton(text: L10n.commonRetry) { onRetry() }
                    }
                    .padding(.horizontal, 4)
                }
                ForEach(Array(novels.enumerated()), id: \.element.id) { index, novel in
                    NovelCard(novel: novel) { onOpenNovel(novel) }
                        .onAppear {
                            if index >= novels.count - 3 { onLoadMore() }
                        }
                }
            }
            .padding(.top, 8)
        }
        if error == nil || !novels.isEmpty {
            FeedTail(loading: loadingMore, end: end, empty: novels.isEmpty, onLoadMore: onLoadMore)
        }
    }

    // MARK: - 追更列表

    private var seriesShelf: some View {
        let rows = SeriesLibrary.shelf(items: Array(series.entries.values), owner: owner, filter: .current)
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                ScrollOffsetReporter()
                feedHeader
                if rows.isEmpty {
                    StateCard(text: L10n.feedYourShelfIsEmptyFollow)
                        .padding(.top, 16)
                } else {
                    HStack(spacing: 10) {
                        Text(L10n.feedUnread(String(describing: rows.filter(\.unread).count), String(describing: rows.count)))
                            .font(.system(size: 11))
                            .foregroundStyle(colors.onSurfaceVariant)
                        Spacer(minLength: 0)
                        FlatTextButton(text: series.busy ? L10n.commonChecking : L10n.commonCheckForUpdates) {
                            Task { await series.checkUpdates() }
                        }
                        .disabled(series.busy)
                    }
                    ForEach(rows, id: \.key) { row in
                        Button {
                            Haptics.shared.impact(.light)
                            onOpenSeries(row.ref)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(row.ref.novel ? L10n.commonNovel : L10n.commonManga)  ·  \(row.unread ? L10n.feedLatestChapterUnread : L10n.feedLatestChapterRead)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(row.unread ? colors.primary : colors.onSurfaceVariant)
                                Text(row.ref.title.isEmpty ? "#\(row.ref.id)" : row.ref.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(colors.onSurface)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                if let latest = row.latest {
                                    Text(latest.title.isEmpty ? "#\(latest.id)" : latest.title)
                                        .font(.system(size: 11))
                                        .foregroundStyle(colors.onSurfaceVariant)
                                        .lineLimit(2)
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
                cloudWatchSection
            }
            .padding(.horizontal, 16)
            .padding(.bottom, mainBottomPadding(metrics))
        }
        .trackScrollOffset { onScrollOffset($0) }
        .refreshable {
            await series.checkUpdates()
            await viewModel.refreshCloudWatchAsync()
        }
        .task {
            viewModel.ensureCloudWatchLoaded()
            if !rows.isEmpty { await series.checkUpdates() }
        }
    }

    @ViewBuilder
    private var cloudWatchSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(viewModel.cloudWatchLoaded
                     ? L10n.feedPixivCloudFollowedSeries2(String(describing: viewModel.cloudWatch.count))
                     : L10n.feedPixivCloudFollowedSeries)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: 0)
            }
            .padding(.top, 10)

            if viewModel.cloudWatchLoading && viewModel.cloudWatch.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(L10n.feedLoadingPixivCloudFollowedSeries)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
                .padding(.vertical, 12)
            } else if let error = viewModel.cloudWatchError {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                    FlatTextButton(text: L10n.commonRetry) {
                        Task { await viewModel.refreshCloudWatchAsync() }
                    }
                }
                .padding(.vertical, 8)
            } else if viewModel.cloudWatchLoaded && viewModel.cloudWatch.isEmpty {
                Text(L10n.feedNoFollowedNovelSeriesIn)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(.vertical, 10)
            } else {
                ForEach(viewModel.cloudWatch) { item in
                    Button {
                        Haptics.shared.impact(.light)
                        onOpenSeries(item.ref)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(L10n.feedNovelCloudFollowing)
                                .font(.system(size: 11))
                                .foregroundStyle(colors.primary)
                            Text(item.ref.title.isEmpty ? "\(L10n.feedNovelSeries) #\(item.ref.id)" : item.ref.title)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            if let latest = item.latest {
                                Text(latest.title.isEmpty ? "#\(latest.id)" : latest.title)
                                    .font(.system(size: 11))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                    .lineLimit(2)
                                if !latest.date.isEmpty {
                                    Text(String(latest.date.prefix(10)))
                                        .font(.system(size: 10))
                                        .foregroundStyle(colors.onSurfaceVariant.opacity(0.8))
                                }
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
        }
    }
}

/// 动态分区尾部：加载 / 到底 / 继续加载。
@MainActor
private struct FeedTail: View {
    let loading: Bool
    let end: Bool
    let empty: Bool
    let onLoadMore: () -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        HStack {
            Spacer()
            if loading {
                ProgressView()
            } else if end {
                Text(empty ? L10n.feedNothingHereYet : L10n.feedAllCaughtUp)
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
            } else {
                FlatTextButton(text: L10n.feedScrollUpForMore) {
                    onLoadMore()
                }
            }
            Spacer()
        }
        .padding(.vertical, 16)
        .onAppear {
            if !loading && !end { onLoadMore() }
        }
    }
}

@MainActor
private struct FeedCard: View {
    let entry: FeedEntry
    let maxPixel: Int
    var selectionMode: Bool = false
    var isSelected: Bool = false
    var onLongPress: ((Illust) -> Void)? = nil
    var onSelect: ((Illust) -> Void)? = nil
    let onOpenDetail: (Illust) -> Void
    let onOpenUser: (Int64) -> Void

    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.pexiovColors) private var colors
    @State private var longPressFiredAt: Date?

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
            return AppFormat.dateTime(date)
        }
        return work.createDateLabel
    }

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Button {
                        if let firedAt = longPressFiredAt,
                           Date().timeIntervalSince(firedAt) < 0.6 {
                            longPressFiredAt = nil
                            return
                        }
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
                    .disabled(selectionMode)

                    Spacer(minLength: 0)

                    FeedFavoriteButton(work: work)
                        .padding(.trailing, 4)
                        .allowsHitTesting(!selectionMode)
                }

                Button {
                    if let firedAt = longPressFiredAt,
                       Date().timeIntervalSince(firedAt) < 0.6 {
                        longPressFiredAt = nil
                        return
                    }
                    Haptics.shared.impact(.light)
                    if selectionMode {
                        onSelect?(work)
                    } else {
                        onOpenDetail(work)
                    }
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
        .overlay {
            if selectionMode && !isSelected {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.black.opacity(0.20))
                    .allowsHitTesting(false)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(selectionMode && isSelected ? colors.primary : Color.clear, lineWidth: 2)
                .allowsHitTesting(false)
        )
        .overlay(alignment: .topLeading) {
            if selectionMode {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(isSelected ? colors.primary : Color.white)
                    .background(Circle().fill(Color.black.opacity(0.36)))
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                guard !selectionMode, let onLongPress else { return }
                longPressFiredAt = Date()
                Haptics.shared.impact(.medium)
                onLongPress(work)
            }
        )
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
            .accessibilityLabel(starred ? L10n.commonRemoveFromLocalFavorites : L10n.commonAddToLocalFavorites)
    }
}
