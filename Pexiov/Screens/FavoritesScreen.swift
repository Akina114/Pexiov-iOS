import SwiftUI
import PexiovCore

/// 星标页（对应原版 `FavoritesScreen.kt`）：
/// 本地星标 + 账号公开 / 私密收藏（分页、标签筛选、刷新）。登录后公开快照与本地星标合并展示。
@MainActor
struct FavoritesScreen: View {
    let onOpenDetail: (Illust) -> Void
    var onOpenPrivateDetail: ((Illust) -> Void)? = nil
    var onOpenNovel: (Novel) -> Void = { _ in }
    var onOpenLogin: () -> Void = {}
    var onScrollOffset: (CGFloat) -> Void = { _ in }

    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var favorites = FavoritesStore.shared
    @ObservedObject private var novelFavorites = NovelFavoritesStore.shared
    @StateObject private var selection = MultiSelectState()
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors

    @StateObject private var pages = BookmarkWorksModel()
    @State private var selected = 0
    @State private var tag: String?
    @State private var showTagPicker = false
    @State private var refresh = 0
    @State private var kind = 0
    @State private var novelSelected = 0
    @State private var novelPublicItems: [Novel] = []
    @State private var novelPrivateItems: [Novel] = []
    @State private var novelRemoteLoading = false
    @State private var novelRemoteGeneration: UInt64 = 0
    @State private var novelRemoteError: String?
    @State private var novelRefresh = 0

    private var options: [String] { [L10n.favoriteLocal, L10n.commonPublic, L10n.bookmarkPrivate] }
    private var novelOptions: [String] { [L10n.favoriteLike, L10n.commonPublic, L10n.bookmarkPrivate] }

    private var owner: Int64 { favorites.currentOwner }

    private var visibility: BookmarkVisibility? {
        switch selected {
        case 1: return .public
        case 2: return .private
        default: return nil
        }
    }

    private var rawItems: [Illust] {
        visibility == nil ? favorites.items : pages.items
    }

    private var shownItems: [Illust] {
        ContentFilter.visible(rawItems)
    }

    private var rawNovelItems: [Novel] {
        switch novelSelected {
        case 1: return novelPublicItems
        case 2: return novelPrivateItems
        default: return novelFavorites.items
        }
    }

    private var shownNovels: [Novel] {
        rawNovelItems.filter { ContentFilter.visible($0) }
    }

    private var novelStateKey: String {
        "\(owner)|\(kind)|\(novelSelected)|\(novelRefresh)"
    }

    private var stateKey: String {
        let revision = visibility != nil ? favorites.accountRevision : 0
        return "\(owner)|\(selected)|\(tag ?? "")|\(refresh)|\(revision)"
    }

    private var tagLabel: String {
        guard let tag else { return L10n.bookmarkAllTags }
        if tag == BookmarkTagPickerView.untagged { return L10n.bookmarkUntagged }
        return "#\(tag)"
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    VStack(alignment: .leading, spacing: 10) {
                        NexioSegmentedControl(
                            options: [L10n.commonIllustration, L10n.commonNovel],
                            selectedIndex: kind,
                            selectOnPress: true
                        ) { index in
                            selection.cancel()
                            kind = index
                            showTagPicker = false
                            novelRemoteError = nil
                        }
                        .padding(.horizontal, 0)

                        if kind == 0 {
                            NexioSegmentedControl(options: options, selectedIndex: selected) { index in
                                selection.cancel()
                                selected = index
                                tag = nil
                                showTagPicker = false
                            }
                            .padding(.horizontal, 0)

                            header
                            content
                        } else {
                            NexioSegmentedControl(options: novelOptions, selectedIndex: novelSelected) { index in
                                selection.cancel()
                                novelSelected = index
                                novelRemoteError = nil
                            }
                            .padding(.horizontal, 0)

                            novelHeader
                            novelContent
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, mainTopPadding(metrics))
                    .padding(.bottom, mainBottomPadding(metrics))
                }
            }
            .trackScrollOffset { onScrollOffset($0) }

            if showTagPicker, let visibility, owner > 0 {
                BookmarkTagPickerView(
                    owner: owner,
                    visibility: visibility,
                    filtering: true,
                    onPick: { picked in
                        selection.cancel()
                        tag = picked
                        showTagPicker = false
                    },
                    onDismiss: { showTagPicker = false }
                )
            }
        }
        .task(id: owner) {
            favorites.resetAccount(owner)
        }
        .onChange(of: owner) { _, _ in
            selected = 0
            novelSelected = 0
            tag = nil
            showTagPicker = false
            novelPublicItems = []
            novelPrivateItems = []
            novelRemoteError = nil
            selection.cancel()
        }
        .overlay {
            if kind == 0 {
                MultiSelectOverlay(
                    state: selection,
                    allItems: shownItems,
                    favoriteTitle: L10n.favoriteRemoveFromFavorites,
                    onFavorite: { await MultiSelectActions.unfavorite($0) },
                    onDownload: { await MultiSelectActions.download($0) }
                )
            }
        }
        .task(id: stateKey) {
            guard kind == 0 else { return }
            guard let visibility, owner > 0 else {
                pages.configure(query: nil)
                return
            }
            let query = BookmarkQuery(owner: owner, visibility: visibility, tag: tag)
            pages.configure(query: query)
            await pages.loadMore()
        }
        .task(id: novelStateKey) {
            guard kind == 1, novelSelected > 0, owner > 0 else { return }
            await loadNovelRemote(owner: owner)
        }
    }

    @ViewBuilder
    private var novelHeader: some View {
        if novelSelected > 0 {
            if owner <= 0 {
                NexioCard(cornerRadius: 20, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L10n.favoriteLogInToViewNovel)
                            .font(.system(size: 13))
                            .foregroundStyle(colors.onSurfaceVariant)
                        FlatTextButton(text: L10n.commonSignIn2) {
                            onOpenLogin()
                        }
                    }
                }
            } else {
                HStack {
                    Spacer()
                    Button {
                        Haptics.shared.impact(.light)
                        novelRefresh += 1
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .frame(width: 42, height: 42)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(novelRemoteLoading)
                    .opacity(novelRemoteLoading ? 0.45 : 1)
                    .accessibilityLabel(L10n.commonRefresh)
                }
            }
        }
    }

    @ViewBuilder
    private var novelContent: some View {
        if novelSelected > 0 && owner <= 0 {
            EmptyView()
        } else if novelSelected > 0 && novelRemoteLoading && rawNovelItems.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
        } else if novelSelected > 0, let error = novelRemoteError, rawNovelItems.isEmpty {
            emptyCard {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                FlatTextButton(text: L10n.commonRetry) {
                    novelRefresh += 1
                }
            }
        } else if shownNovels.isEmpty {
            emptyCard {
                Text(novelEmptyText)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
        } else {
            LazyVStack(spacing: 10) {
                ForEach(shownNovels) { novel in
                    ZStack(alignment: .topTrailing) {
                        NovelCard(novel: novel) {
                            onOpenNovel(novel)
                        }
                        if novelSelected == 0 {
                            Button {
                                Haptics.shared.impact(.light)
                                withAnimation(.easeOut(duration: 0.18)) {
                                    novelFavorites.toggle(novel)
                                }
                            } label: {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(colors.primary)
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(colors.card.opacity(0.92)))
                            }
                            .buttonStyle(.plain)
                            .padding(8)
                            .accessibilityLabel(L10n.favoriteUnlike)
                        }
                    }
                }
            }
        }
    }

    private var novelEmptyText: String {
        if novelSelected == 0 {
            return novelFavorites.items.isEmpty
                ? L10n.favoriteNoLikedNovelsYetTap
                : L10n.favoriteTheseNovelsAreHiddenBy
        }
        if !rawNovelItems.isEmpty {
            return L10n.favoriteTheseNovelsAreHiddenBy
        }
        return novelSelected == 2
            ? L10n.favoriteNoMatchingPrivateNovelBookmarks
            : L10n.favoriteNoMatchingPublicNovelBookmarks
    }

    private func loadNovelRemote(owner: Int64) async {
        novelRemoteGeneration &+= 1
        let token = novelRemoteGeneration
        novelRemoteLoading = true
        novelRemoteError = nil
        defer {
            if token == novelRemoteGeneration { novelRemoteLoading = false }
        }
        let restrict = novelSelected == 1 ? "public" : "private"
        do {
            let items = try await PixivRepository.shared.novelBookmarks(restrict: restrict)
            guard !Task.isCancelled,
                  token == novelRemoteGeneration,
                  owner == favorites.currentOwner,
                  (restrict == "public" ? novelSelected == 1 : novelSelected == 2) else { return }
            if restrict == "public" {
                novelPublicItems = items
            } else {
                novelPrivateItems = items
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled,
                  token == novelRemoteGeneration,
                  owner == favorites.currentOwner else { return }
            novelRemoteError = ErrorText.of(error)
        }
    }

    @ViewBuilder
    private var header: some View {
        if visibility != nil {
            if owner <= 0 {
                NexioCard(cornerRadius: 20, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L10n.favoriteSignInToTagYour)
                            .font(.system(size: 13))
                            .foregroundStyle(colors.onSurfaceVariant)
                        FlatTextButton(text: L10n.commonSignIn2) {
                            onOpenLogin()
                        }
                    }
                }
            } else {
                HStack(spacing: 6) {
                    Button {
                        Haptics.shared.impact(.light)
                        showTagPicker = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(colors.primary)
                            Text(tagLabel)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(colors.primary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 40)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        Haptics.shared.impact(.light)
                        refresh += 1
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(colors.onSurfaceVariant)
                            .frame(width: 42, height: 42)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(pages.loading)
                    .opacity(pages.loading ? 0.45 : 1)
                    .accessibilityLabel(L10n.commonRefresh)
                }
                .padding(.trailing, 2)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if visibility != nil, owner <= 0 {
            EmptyView()
        } else if shownItems.isEmpty {
            emptyState
        } else {
            grid
            if visibility != nil, owner > 0 {
                remoteFooter
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if let visibility, owner > 0 {
            if pages.failed, pages.items.isEmpty {
                emptyCard {
                    Text(L10n.commonCouldnTLoadPleaseTry)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                    FlatTextButton(text: L10n.commonRetry) {
                        Task { await pages.loadMore() }
                    }
                }
            } else if !pages.loaded {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
            } else if !rawItems.isEmpty {
                emptyCard {
                    Text(L10n.favoriteTheseWorksAreHiddenBy)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            } else {
                emptyCard {
                    Text(visibility == .private ? L10n.favoriteNoMatchingPrivateBookmarksTry : L10n.favoriteNoMatchingBookmarksTryA)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            }
        } else if favorites.items.isEmpty {
            emptyCard {
                Text(L10n.favoriteNoSavedWorksYetTap)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
        } else {
            emptyCard {
                Text(L10n.favoriteTheseWorksAreHiddenBy)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
        }
    }

    private func emptyCard<Content: View>(@ViewBuilder content: @escaping () -> Content) -> some View {
        NexioCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var grid: some View {
        let items = shownItems
        let columns = settings.gridColumns
        let availWidth = metrics.contentWidth - 32
        if columns <= 1 {
            LazyVStack(spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, illust in
                    IllustCard(
                        illust: illust,
                        showRank: false,
                        selectionMode: selection.editing,
                        isSelected: selection.selectedIds.contains(illust.id),
                        onLongPress: { selection.begin(illust) }
                    ) {
                        if selection.editing {
                            selection.toggle(illust)
                        } else {
                            open(illust)
                        }
                    }
                    .onAppear {
                        if visibility != nil, index >= items.count - 3 {
                            Task { await pages.loadMore() }
                        }
                    }
                }
            }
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
                    showRank: false,
                    selectionMode: selection.editing,
                    isSelected: selection.selectedIds.contains(illust.id),
                    onLongPress: { selection.begin(illust) }
                ) {
                    if selection.editing {
                        selection.toggle(illust)
                    } else {
                        open(illust)
                    }
                }
                .onAppear {
                    if visibility != nil,
                       let index = items.firstIndex(where: { $0.id == illust.id }),
                       index >= items.count - columns * 2 {
                        Task { await pages.loadMore() }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var remoteFooter: some View {
        if pages.failed {
            VStack(spacing: 8) {
                Text(L10n.commonCouldnTLoadPleaseTry)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                FlatTextButton(text: L10n.commonRetry) {
                    Task { await pages.loadMore() }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        } else if pages.loading, !shownItems.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
    }

    private func open(_ illust: Illust) {
        if visibility == .private, let onOpenPrivateDetail {
            onOpenPrivateDetail(illust)
        } else {
            onOpenDetail(illust)
        }
    }
}
