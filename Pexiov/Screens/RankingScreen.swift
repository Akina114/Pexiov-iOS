import SwiftUI
import PexiovCore

/// 排行页（对应原版 `RankingScreen.kt`）：
/// 日 / 周 / 月 / 原创四档 + 按天翻榜 / 日历选日期 + 热门标签 + R-18 折叠区（登录 + 设置开启后可见）。
@MainActor
struct RankingScreen: View {
    @ObservedObject var viewModel: RankingViewModel
    let onOpenDetail: (Illust) -> Void
    var onDateSheetVisibilityChange: (Bool) -> Void = { _ in }
    var onOpenTag: (String) -> Void = { _ in }
    var onScrollOffset: (CGFloat) -> Void = { _ in }

    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var mutes = MuteStore.shared
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors
    @State private var lastNormalIndex = 0
    @StateObject private var selection = MultiSelectState()

    /// 统一过 R-18 / R-18G / AI / 本地屏蔽过滤后的展示列表。
    private var shownItems: [Illust] {
        ContentFilter.visible(viewModel.items)
    }

    private let normalModes: [RankingMode] = [.daily, .weekly, .monthly, .original]
    private let r18Modes: [RankingMode] = RankingMode.allCases.filter(\.r18)

    var body: some View {
        let directIndex = normalModes.firstIndex(of: viewModel.mode)
        let selectedIndex = directIndex ?? lastNormalIndex
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            if let error = viewModel.error, viewModel.items.isEmpty {
                VStack(spacing: 12) {
                    StateCard(text: error)
                    FlatTextButton(text: L10n.rankingTryAgain) { viewModel.refresh() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            } else {
                listContent(selectedIndex: selectedIndex)
            }
        }
        .overlay {
            MultiSelectOverlay(
                state: selection,
                allItems: shownItems,
                favoriteTitle: L10n.commonBookmarks2,
                onFavorite: { await MultiSelectActions.favorite($0) },
                onDownload: { await MultiSelectActions.download($0) }
            )
        }
        .onChange(of: viewModel.mode, initial: true) { _, newMode in
            if let idx = normalModes.firstIndex(of: newMode) {
                lastNormalIndex = idx
            }
            selection.cancel()
        }
    }

    @ViewBuilder
    private var filteredEmptyState: some View {
        if viewModel.mode.r18 {
            VStack(spacing: 10) {
                StateCard(text: L10n.rankingAllR18RankingItems)
                Text(L10n.rankingCheckR18R18g)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                FlatTextButton(text: L10n.followGoToSettings) {
                    router.push(.settings)
                }
            }
            .padding(.top, 10)
        } else {
            StateCard(text: L10n.rankingNoWorksToShowWith)
                .padding(.top, 10)
        }
    }

    @ViewBuilder
    private func listContent(selectedIndex: Int) -> some View {
        let items = shownItems
        let columns = settings.gridColumns
        // TopBarDateRow 自带的上内边距比列表/卡片首项小：整体上提 16pt，让日期行紧贴折叠大标题（对齐原版 14–16pt 的视觉间距）。
        let topPadding = metrics.isWide ? mainTopPadding(metrics) : mainTopPadding(metrics) - 16
        let bottomPadding = mainBottomPadding(metrics)
        let horizontal: CGFloat = 16
        let availWidth = metrics.contentWidth - horizontal * 2

        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                        .id("rankingTop")
                    VStack(spacing: 0) {
                        RankingHeader(
                            viewModel: viewModel,
                            normalModes: normalModes,
                            r18Modes: r18Modes,
                            selectedIndex: selectedIndex,
                            onDateSheetVisibilityChange: onDateSheetVisibilityChange,
                            onOpenTag: onOpenTag
                        )

                        if columns <= 1 {
                            LazyVStack(spacing: 10) {
                                if viewModel.items.isEmpty {
                                    ForEach(0..<4, id: \.self) { _ in TileSkeleton() }
                                } else if items.isEmpty {
                                    filteredEmptyState
                                } else {
                                    ForEach(items) { illust in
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
                                    }
                                }
                            }
                            .padding(.top, 10)
                        } else {
                            if viewModel.items.isEmpty {
                                SkeletonGrid(columns: columns)
                                    .padding(.top, 10)
                            } else if items.isEmpty {
                                filteredEmptyState
                            } else {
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
                                }
                                .padding(.top, 10)
                            }
                        }
                    }
                    .padding(.horizontal, horizontal)
                    .padding(.top, topPadding)
                    .padding(.bottom, bottomPadding)
                }
            }
            .trackScrollOffset { onScrollOffset($0) }
            .onChange(of: viewModel.pendingScrollReset) { _, pending in
                if pending {
                    proxy.scrollTo("rankingTop", anchor: .top)
                    viewModel.consumeScrollReset()
                }
            }
            .onAppear {
                if viewModel.pendingScrollReset {
                    proxy.scrollTo("rankingTop", anchor: .top)
                    viewModel.consumeScrollReset()
                }
            }
        }
    }
}

/// 排行页头部：日期行 + 四档分段 + 热门标签 + R-18 折叠区。
@MainActor
private struct RankingHeader: View {
    @ObservedObject var viewModel: RankingViewModel
    let normalModes: [RankingMode]
    let r18Modes: [RankingMode]
    let selectedIndex: Int
    let onDateSheetVisibilityChange: (Bool) -> Void
    let onOpenTag: (String) -> Void

    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var material = AppMaterialSettings.shared
    @Environment(\.pexiovColors) private var colors
    @State private var r18Expanded = false

    var body: some View {
        VStack(spacing: 0) {
            TopBarDateRow(
                date: viewModel.date,
                onSelectDate: { viewModel.selectDate($0) },
                onSheetVisibilityChange: onDateSheetVisibilityChange
            )
            NexioSegmentedControl(
                options: normalModes.map(\.label),
                selectedIndex: selectedIndex,
                surfaceAlpha: material.segmentedGlassAlpha,
                onSelect: { viewModel.selectMode(normalModes[$0]) }
            )
            .padding(.vertical, 6)

            HotTagRow(onOpenTag: onOpenTag)

            if auth.isLoggedIn && settings.r18Enabled {
                r18Card
                    .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder
    private var r18Card: some View {
        let isR18 = viewModel.mode.r18
        NexioCard(cornerRadius: 20, padding: 0) {
            VStack(spacing: 0) {
                Button {
                    Haptics.shared.impact(.light)
                    withAnimation(.easeInOut(duration: 0.22)) {
                        r18Expanded.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(L10n.rankingR18Ranking)
                            .font(.system(size: 14))
                            .foregroundStyle(isR18 ? colors.primary : colors.onSurface)
                        Spacer(minLength: 0)
                        Text(isR18 ? viewModel.mode.label : L10n.rankingCollapsed)
                            .font(.system(size: 12))
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if r18Expanded || isR18 {
                    let r18Index = r18Modes.firstIndex(of: viewModel.mode) ?? 0
                    NexioSegmentedControl(
                        options: r18Modes.map(\.label),
                        selectedIndex: r18Index,
                        surfaceAlpha: material.segmentedGlassAlpha,
                        onSelect: { index in
                            viewModel.selectMode(r18Modes[index])
                            withAnimation(.easeInOut(duration: 0.22)) {
                                r18Expanded = false
                            }
                        }
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }
}

/// 排行页顶部的热门标签横条：点一下按该标签 + 热度看高人气作品。
@MainActor
private struct HotTagRow: View {
    let onOpenTag: (String) -> Void

    @Environment(\.pexiovColors) private var colors
    @State private var tags: [RecommendedTag] = []

    var body: some View {
        VStack(spacing: 0) {
            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(tags) { tag in
                            Button {
                                Haptics.shared.impact(.light)
                                onOpenTag(tag.tag)
                            } label: {
                                Text("#\(tag.tag)")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(colors.onSurface)
                                    .lineLimit(1)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(colors.card)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .padding(.horizontal, 16)
            }
        }
        .task {
            tags = await PixivRepository.shared.recommendedTags(limit: 10)
        }
    }
}
