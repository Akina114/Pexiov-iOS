import SwiftUI
import PexiovCore

/// 星标页（对应原版 `FavoritesScreen.kt`）：
/// 本地星标 + 账号公开 / 私密收藏（分页、标签筛选、刷新）。登录后公开快照与本地星标合并展示。
@MainActor
struct FavoritesScreen: View {
    let onOpenDetail: (Illust) -> Void
    var onOpenPrivateDetail: ((Illust) -> Void)? = nil
    var onOpenLogin: () -> Void = {}
    var onScrollOffset: (CGFloat) -> Void = { _ in }

    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var favorites = FavoritesStore.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var mutes = MuteStore.shared
    @Environment(\.pexMetrics) private var metrics
    @Environment(\.pexiovColors) private var colors

    @StateObject private var pages = BookmarkWorksModel()
    @State private var selected = 0
    @State private var tag: String?
    @State private var showTagPicker = false
    @State private var refresh = 0

    private var options: [String] { [I18n.t("本地"), I18n.t("公开"), I18n.t("私密")] }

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

    private var stateKey: String {
        let revision = visibility != nil ? favorites.accountRevision : 0
        return "\(owner)|\(selected)|\(tag ?? "")|\(refresh)|\(revision)"
    }

    private var tagLabel: String {
        guard let tag else { return I18n.t("所有标签") }
        if tag == BookmarkTagPickerView.untagged { return I18n.t("未分类") }
        return "#\(tag)"
    }

    var body: some View {
        ZStack {
            colors.pageBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ScrollOffsetReporter()
                    VStack(alignment: .leading, spacing: 10) {
                        NexioSegmentedControl(options: options, selectedIndex: selected) { index in
                            selected = index
                            tag = nil
                            showTagPicker = false
                        }
                        .padding(.horizontal, 0)

                        header
                        content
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
            tag = nil
            showTagPicker = false
        }
        .task(id: stateKey) {
            guard let visibility, owner > 0 else {
                pages.configure(query: nil)
                return
            }
            let query = BookmarkQuery(owner: owner, visibility: visibility, tag: tag)
            pages.configure(query: query)
            await pages.loadMore()
        }
    }

    @ViewBuilder
    private var header: some View {
        if visibility != nil {
            if owner <= 0 {
                NexioCard(cornerRadius: 20, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(I18n.t("登录后就能给收藏分标签，找起来更快喵"))
                            .font(.system(size: 13))
                            .foregroundStyle(colors.onSurfaceVariant)
                        FlatTextButton(text: I18n.t("登录")) {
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
                    .accessibilityLabel(I18n.t("刷新"))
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
                    Text(I18n.t("加载失败，请重试。"))
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                    FlatTextButton(text: I18n.t("重试")) {
                        Task { await pages.loadMore() }
                    }
                }
            } else if !pages.loaded {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
            } else if !rawItems.isEmpty {
                emptyCard {
                    Text(I18n.t("按你的偏好，这些作品先藏起来了喵"))
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            } else {
                emptyCard {
                    Text(visibility == .private ? I18n.t("没有匹配的私密收藏，换个标签试试喵") : I18n.t("没找到匹配的收藏，换个标签试试喵"))
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                }
            }
        } else if favorites.items.isEmpty {
            emptyCard {
                Text(I18n.t("还没有收藏作品喵，轻点封面左上角的爱心试试"))
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
        } else {
            emptyCard {
                Text(I18n.t("按你的偏好，这些作品先藏起来了喵"))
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
                ForEach(Array(items.enumerated()), id: \.offset) { index, illust in
                    IllustCard(illust: illust, showRank: false) {
                        open(illust)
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
                heightFor: { illust, colWidth in
                    Masonry.tileHeight(
                        illust,
                        columnWidth: colWidth,
                        rowScale: settings.gridRowScale,
                        columns: columns
                    )
                }
            ) { illust in
                IllustTile(illust: illust, showRank: false) {
                    open(illust)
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
                Text(I18n.t("加载失败，请重试。"))
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
                FlatTextButton(text: I18n.t("重试")) {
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
