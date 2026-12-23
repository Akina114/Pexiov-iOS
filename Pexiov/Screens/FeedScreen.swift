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

    @State private var showSettings = false

    private var owner: Int64 {
        #if DEBUG
        if UserDefaults.standard.object(forKey: "pexiovFeedOwner") != nil {
            return Int64(UserDefaults.standard.integer(forKey: "pexiovFeedOwner"))
        }
        #endif
        return auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
    }

    private var tabs: [(id: Int, title: String)] {
        var out: [(Int, String)] = [(0, I18n.t("关注者"))]
        if settings.feedShowShelf { out.append((1, I18n.t("追更列表"))) }
        if settings.feedShowUsers { out.append((2, I18n.t("好P友"))) }
        if settings.feedShowNew { out.append((3, I18n.t("最新"))) }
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
                if UserDefaults.standard.bool(forKey: "pexiovFeedSheet") {
                    showSettings = true
                }
                #endif
            }
        }
        .onChange(of: settings.feedShowShelf) { _, _ in normalizeTab() }
        .onChange(of: settings.feedShowUsers) { _, _ in normalizeTab() }
        .onChange(of: settings.feedShowNew) { _, _ in normalizeTab() }
        .sheet(isPresented: $showSettings) {
            FeedSettingsSheet()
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
                Button {
                    Haptics.shared.impact(.light)
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: 42, height: 42)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .pexiovGlass(Circle())
                .accessibilityLabel(I18n.t("动态设置"))
            }

            if viewModel.tab == 2 || viewModel.tab == 3 {
                let isMypixiv = viewModel.tab == 2
                NexioSegmentedControl(
                    options: [I18n.t("插画·漫画"), I18n.t("小说")],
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
                if columns <= 1 {
                    LazyVStack(spacing: 14) {
                        if viewModel.failedOffset == 0 { retryView }
                        if viewModel.owner != owner || (viewModel.page == nil && viewModel.failedOffset == nil) {
                            ProgressView().padding(.vertical, 48)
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
                } else {
                    if viewModel.owner != owner || (viewModel.page == nil && viewModel.failedOffset == nil) {
                        ProgressView().padding(.vertical, 48)
                    } else if entries.isEmpty && viewModel.failedOffset == nil {
                        StateCard(text: I18n.t("暂时没看到新作，晚点再来喵"))
                            .padding(.vertical, 24)
                    } else {
                        MasonryGrid(
                            items: entries.map(\.work),
                            columns: columns,
                            availableWidth: availWidth,
                            spacing: 10,
                            rowScale: settings.gridRowScale
                        ) { illust in
                            IllustTile(illust: illust) { onOpenDetail(illust) }
                                .onAppear {
                                    if let index = entries.firstIndex(where: { $0.work.id == illust.id }),
                                       index >= entries.count - columns * 2 {
                                        viewModel.loadMore()
                                    }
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
            if failure > 0 { retryView }
        } else if viewModel.page == nil {
            EmptyView()
        } else if viewModel.owner != owner || viewModel.loadingMore {
            ProgressView().padding(.vertical, 18)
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
                    .task(id: next) { viewModel.loadMore() }
            }
        } else {
            Text(entries.isEmpty ? I18n.t("暂时没看到新作，晚点再来喵") : I18n.t("新作都看完啦，歇歇眼睛喵"))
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
                        onLoadMore: { viewModel.loadMoreMypixiv() }
                    )
                } else {
                    workSection(
                        items: items,
                        loading: viewModel.mypixivWorksLoading,
                        loadingMore: viewModel.mypixivWorksLoadingMore,
                        end: viewModel.mypixivWorksEnd,
                        loaded: viewModel.mypixivWorksLoaded,
                        emptyText: I18n.t("好P友暂时没发新作喵"),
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
                        onLoadMore: { viewModel.loadMoreNew() }
                    )
                } else {
                    workSection(
                        items: items,
                        loading: viewModel.newWorksLoading,
                        loadingMore: viewModel.newWorksLoadingMore,
                        end: viewModel.newWorksEnd,
                        loaded: viewModel.newWorksLoaded,
                        emptyText: I18n.t("暂时没有最新作品喵"),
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
        onLoadMore: @escaping () -> Void
    ) -> some View {
        let columns = settings.gridColumns
        let availWidth = max(1, metrics.contentWidth - 32)
        if loading && items.isEmpty {
            SkeletonGrid(columns: max(columns, 1))
                .padding(.top, 8)
        } else if items.isEmpty && loaded {
            StateCard(text: emptyText).padding(.vertical, 24)
        } else if columns <= 1 {
            LazyVStack(spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, illust in
                    IllustCard(illust: illust) { onOpenDetail(illust) }
                        .onAppear {
                            if index >= items.count - 3 { onLoadMore() }
                        }
                }
            }
            .padding(.top, 8)
        } else {
            MasonryGrid(
                items: items,
                columns: columns,
                availableWidth: availWidth,
                spacing: 10,
                rowScale: settings.gridRowScale
            ) { illust in
                IllustTile(illust: illust) { onOpenDetail(illust) }
                    .onAppear {
                        if let index = items.firstIndex(where: { $0.id == illust.id }),
                           index >= items.count - columns * 2 {
                            onLoadMore()
                        }
                    }
            }
            .padding(.top, 8)
        }
        FeedTail(loading: loadingMore, end: end, empty: items.isEmpty, onLoadMore: onLoadMore)
    }

    @ViewBuilder
    private func novelSection(
        novels: [Novel],
        loading: Bool,
        loadingMore: Bool,
        end: Bool,
        loaded: Bool,
        onLoadMore: @escaping () -> Void
    ) -> some View {
        if loading && novels.isEmpty {
            VStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { _ in TileSkeleton() }
            }
            .padding(.top, 8)
        } else if novels.isEmpty && loaded {
            StateCard(text: I18n.t("暂时没有小说喵")).padding(.vertical, 24)
        } else {
            LazyVStack(spacing: 10) {
                ForEach(Array(novels.enumerated()), id: \.offset) { index, novel in
                    NovelCard(novel: novel) { onOpenNovel(novel) }
                        .onAppear {
                            if index >= novels.count - 3 { onLoadMore() }
                        }
                }
            }
            .padding(.top, 8)
        }
        FeedTail(loading: loadingMore, end: end, empty: novels.isEmpty, onLoadMore: onLoadMore)
    }

    // MARK: - 追更列表

    private var seriesShelf: some View {
        let rows = SeriesLibrary.shelf(items: Array(series.entries.values), owner: owner, filter: .current)
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                ScrollOffsetReporter()
                feedHeader
                if rows.isEmpty {
                    StateCard(text: I18n.t("架子还空着喵。在漫画或小说的系列目录点「追更」，就能放到这里啦"))
                        .padding(.top, 16)
                } else {
                    HStack(spacing: 10) {
                        Text(I18n.f("未读 {0} / {1}", String(describing: rows.filter(\.unread).count), String(describing: rows.count)))
                            .font(.system(size: 11))
                            .foregroundStyle(colors.onSurfaceVariant)
                        Spacer(minLength: 0)
                        FlatTextButton(text: series.busy ? I18n.t("检查中…") : I18n.t("检查更新")) {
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
                                Text("\(row.ref.novel ? I18n.t("小说") : I18n.t("漫画"))  ·  \(row.unread ? I18n.t("最新篇未读") : I18n.t("最新篇已读"))")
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
            }
            .padding(.horizontal, 16)
            .padding(.bottom, mainBottomPadding(metrics))
        }
        .trackScrollOffset { onScrollOffset($0) }
        .refreshable { await series.checkUpdates() }
        .task {
            if !rows.isEmpty { await series.checkUpdates() }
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
                Text(empty ? I18n.t("这里还空着喵") : I18n.t("都看完啦喵"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(colors.onSurfaceVariant)
            } else {
                FlatTextButton(text: I18n.t("继续上滑看更多")) {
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

/// 动态设置：显示哪些标签 + 列数。
@MainActor
private struct FeedSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = SettingsStore.shared
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(I18n.t("动态页标签"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(colors.onSurfaceVariant)
                    VStack(spacing: 0) {
                        toggleRow(I18n.t("追更列表"), value: settings.feedShowShelf) {
                            settings.updateFeedShowShelf($0)
                        }
                        Divider().opacity(0.4)
                        toggleRow(I18n.t("好P友"), value: settings.feedShowUsers) {
                            settings.updateFeedShowUsers($0)
                        }
                        Divider().opacity(0.4)
                        toggleRow(I18n.t("最新"), value: settings.feedShowNew) {
                            settings.updateFeedShowNew($0)
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(colors.card)
                    )

                    Text(I18n.t("动态页排列"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(colors.onSurfaceVariant)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(I18n.t("动态页列数"))
                            .font(.system(size: 14))
                            .foregroundStyle(colors.onSurface)
                        HStack(spacing: 8) {
                            ForEach(1...4, id: \.self) { count in
                                Button {
                                    Haptics.shared.impact(.light)
                                    settings.updateFeedColumns(count)
                                } label: {
                                    Text(count == 1 ? I18n.t("单列") : I18n.f("{0} 列", String(describing: count)))
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(settings.feedColumns == count ? colors.onPrimary : colors.onSurface)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(
                                            Capsule().fill(settings.feedColumns == count ? colors.primary : colors.surfaceVariant.opacity(0.5))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(colors.card)
                    )
                }
                .padding(16)
            }
            .background(colors.pageBackground)
            .navigationTitle(I18n.t("动态设置"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(I18n.t("完成")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func toggleRow(_ title: String, value: Bool, onChange: @escaping (Bool) -> Void) -> some View {
        Button {
            Haptics.shared.impact(.light)
            onChange(!value)
        } label: {
            HStack {
                Text(title)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurface)
                Spacer()
                Image(systemName: value ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19))
                    .foregroundStyle(value ? colors.primary : colors.onSurfaceVariant)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
