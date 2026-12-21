import SwiftUI
import PexiovCore

/// 热门标签墙中的一块：3 列 × 3 行（9 个）、每列三格高度互补，整块上下边缘齐平。
/// 相比原版 4 列 × 2 行的 8 格，单卡更宽更高，标签文字更易读。
@MainActor
struct TagBlock: View {
    let tags: [RecommendedTag]
    let availableWidth: CGFloat
    let onPickTag: (String) -> Void

    @ObservedObject private var auth = AuthManager.shared
    @ObservedObject private var favorites = TagFavorites.shared
    @Environment(\.pexiovColors) private var colors

    private static let columns = 3
    private static let rows = 3
    private static let spacing: CGFloat = 8
    /// 每列三格的高度系数之和（乘列宽即该列总高）；三列之和相同，保证上下边缘齐平。
    private static let blockFraction: CGFloat = 2.2
    private static let heightFractions: [[CGFloat]] = [
        [0.76, 0.72, 0.72],
        [0.68, 0.82, 0.70],
        [0.80, 0.66, 0.74],
    ]

    var body: some View {
        let colW = max(1, (availableWidth - Self.spacing * CGFloat(Self.columns - 1)) / CGFloat(Self.columns))
        let bandHeight = Self.blockFraction * colW + Self.spacing * CGFloat(Self.rows - 1)
        let chunkSize = Self.columns * Self.rows
        VStack(alignment: .leading, spacing: 8) {
            SmallTitle(text: auth.isLoggedIn ? I18n.t("热门标签") : I18n.t("推荐标签"))
            ForEach(Array(tags.chunked(into: chunkSize).enumerated()), id: \.offset) { _, chunk in
                HStack(alignment: .top, spacing: Self.spacing) {
                    ForEach(0..<Self.columns, id: \.self) { col in
                        VStack(spacing: Self.spacing) {
                            ForEach(0..<Self.rows, id: \.self) { row in
                                let index = row * Self.columns + col
                                if chunk.indices.contains(index) {
                                    let tag = chunk[index]
                                    let isFavorite = favorites.contains(tag.tag)
                                    TagTile(tag: tag) { onPickTag(SearchQuery.tagToken(tag.tag)) }
                                        .frame(width: colW, height: Self.heightFractions[col][row] * colW)
                                        .overlay(alignment: .topTrailing) {
                                            if isFavorite {
                                                Image(systemName: "star.fill")
                                                    .font(.system(size: 11, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .shadow(color: .black.opacity(0.45), radius: 3, x: 0, y: 1)
                                                    .padding(7)
                                            }
                                        }
                                        .simultaneousGesture(
                                            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                                                Haptics.shared.impact(.medium)
                                                favorites.toggle(tag.tag)
                                            }
                                        )
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(width: colW, height: bandHeight, alignment: .top)
                    }
                }
            }
        }
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.pageBackground)
    }
}

/// 标签墙 + 搜索历史（热门标签整块 sticky，搜索历史在它下面滚）。
@MainActor
struct TagWall: View {
    let tags: [RecommendedTag]
    let availableWidth: CGFloat
    let onPickTag: (String) -> Void
    var onPickFavoriteTag: (String) -> Void = { _ in }

    @ObservedObject private var history = SearchHistory.shared
    @ObservedObject private var favorites = TagFavorites.shared
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 8, pinnedViews: [.sectionHeaders]) {
                Section {
                    if !favorites.items.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                SmallTitle(text: I18n.t("我的标签"))
                                Spacer(minLength: 0)
                                Text(I18n.t("点选叠加 · 长按移除"))
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(colors.onSurfaceVariant)
                                    .padding(.trailing, 8)
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(favorites.items, id: \.self) { tag in
                                        Button {
                                            Haptics.shared.impact(.light)
                                            onPickFavoriteTag(tag)
                                        } label: {
                                            Text("#\(tag)")
                                                .font(.system(size: 12))
                                                .foregroundStyle(colors.primary)
                                                .lineLimit(1)
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 7)
                                                .background(Capsule().fill(colors.primary.opacity(0.12)))
                                        }
                                        .buttonStyle(.plain)
                                        .simultaneousGesture(
                                            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                                                Haptics.shared.impact(.light)
                                                favorites.remove(tag)
                                            }
                                        )
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .padding(.top, 8)
                    }
                    if !history.items.isEmpty {
                        HStack(spacing: 8) {
                            SmallTitle(text: I18n.t("搜索历史"))
                            Spacer(minLength: 0)
                            Text(I18n.t("长按删除"))
                                .font(.system(size: 10.5))
                                .foregroundStyle(colors.onSurfaceVariant)
                            FlatTextButton(text: I18n.t("清空")) {
                                history.clear()
                            }
                        }
                        .padding(.top, 8)
                        .padding(.leading, 4)

                        ForEach(history.items, id: \.self) { word in
                            NexioCard(cornerRadius: 20, padding: 0) {
                                Button {
                                    Haptics.shared.impact(.light)
                                    onPickTag(word)
                                } label: {
                                    Text(word)
                                        .font(.system(size: 12))
                                        .foregroundStyle(colors.onSurface)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 12)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .simultaneousGesture(
                                    LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                                        Haptics.shared.impact(.light)
                                        history.remove(word)
                                    }
                                )
                            }
                        }
                    }
                } header: {
                    if !tags.isEmpty {
                        TagBlock(tags: tags, availableWidth: availableWidth, onPickTag: onPickTag)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
    }
}

// MARK: - 搜索筛选浮层（对应 Android 原版 SearchFilterMenu / OverlayDropdownPopup）

enum FilterMenuGroup: String, Hashable {
    case bookmarks, views, period
}

private struct FilterGroupFrameKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// 搜索筛选浮层菜单（对应 Android 原版 SearchFilterMenu / OverlayDropdownPopup）：
/// 排序 + 收藏筛选 / 浏览筛选 / 时间范围（二级原地叠层）+ 刷新当前结果。
/// 点选任意选项立即生效；二级展开时点空白先收二级，再点才关闭整个菜单。
@MainActor
struct SearchFilterMenu: View {
    let sort: Int
    let minBookmarks: Int
    let minViews: Int
    let period: Int
    let isLoggedIn: Bool
    /// 菜单顶部到屏幕底部可用的高度（用于子菜单限高滚动）。
    let availableHeight: CGFloat
    @Binding var expanded: FilterMenuGroup?
    let onSort: (Int) -> Void
    let onMinBookmarks: (Int) -> Void
    let onMinViews: (Int) -> Void
    let onPeriod: (Int) -> Void
    let onRefresh: () -> Void

    @Environment(\.pexiovColors) private var colors
    @State private var groupFrames: [String: CGRect] = [:]
    /// 正在展示的二级分组（收起动画结束后才清空）；submenuOpen / submenuClosing 分别驱动展开与收起的弹性形变。
    @State private var submenuGroup: FilterMenuGroup?
    @State private var submenuOpen = false
    @State private var submenuClosing = false
    @State private var submenuTask: Task<Void, Never>?

    /// 排序：0 = 热度、1 = 最新（日期递减）、2 = 最早（日期递增）。顺序与原版菜单一致。
    private static let sortOptions: [(Int, String)] = [
        (1, I18n.t("日期递减")),
        (2, I18n.t("日期递增")),
        (0, I18n.t("热门排序")),
    ]

    static func periodLabel(_ period: Int) -> String {
        switch period {
        case SearchPeriod.week: return I18n.t("最近一周")
        case SearchPeriod.month: return I18n.t("最近一月")
        case SearchPeriod.year: return I18n.t("最近一年")
        default: return I18n.t("全部时间")
        }
    }

    var body: some View {
        mainPanel
            .onPreferenceChange(FilterGroupFrameKey.self) { frames in
                groupFrames = frames
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.84), value: expanded)
            .onAppear {
                if let group = expanded {
                    submenuClosing = false
                    submenuGroup = group
                    submenuOpen = true
                }
            }
            .onChange(of: expanded) { _, group in
                handleExpandedChange(group)
            }
    }

    /// 二级展开 / 收起：展开时先以收缩态插入面板，再由面板 onAppear 驱动弹簧弹出；
    /// 收起时快速柔和缩回后再卸载；弹簧曲线与主菜单弹出保持一致。
    private func handleExpandedChange(_ group: FilterMenuGroup?) {
        submenuTask?.cancel()
        if let group {
            if submenuGroup != group {
                submenuClosing = false
                submenuGroup = group
                submenuOpen = false
            }
        } else {
            // 收起：面板淡出缩小的同时，被覆盖的一级行在同一曲线下淡回（两行内容一致，交叉淡化不露空档）；
            // 等动画完全结束后再卸载二级面板，避免动画未结束就被移除造成闪烁 / 掉帧。
            withAnimation(.easeInOut(duration: 0.18)) {
                submenuClosing = true
                submenuOpen = false
            }
            submenuTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                submenuGroup = nil
                submenuClosing = false
            }
        }
    }

    private var mainPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(Self.sortOptions.enumerated()), id: \.offset) { _, option in
                optionRow(label: option.1, selected: sort == option.0) {
                    onSort(option.0)
                }
            }

            divider

            if isLoggedIn {
                groupHeader(.bookmarks, title: I18n.t("收藏筛选"), summary: SearchRules.levelLabel(minBookmarks))
                groupHeader(.views, title: I18n.t("浏览筛选"), summary: minViews > 0 ? "≥ \(minViews)" : I18n.t("不限"))
            }
            groupHeader(.period, title: I18n.t("时间范围"), summary: Self.periodLabel(period))

            divider

            optionRow(label: I18n.t("刷新当前结果"), selected: false, showCheck: false) {
                onRefresh()
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .liquidGlass(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
        .coordinateSpace(name: "searchFilterMenu")
        .overlay {
            // 二级展开时的透明拦截层：点面板内其它位置只收二级，不触发一级选项。
            if expanded != nil {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        collapseSubmenu()
                    }
            }
        }
        .overlay(alignment: .topLeading) {
            if let group = submenuGroup, let frame = groupFrames[group.rawValue] {
                submenuPanel(for: group, anchor: frame)
                    .id(group)
                    .onAppear {
                        guard !submenuOpen else { return }
                        submenuClosing = false
                        withAnimation(.spring(response: 0.46, dampingFraction: 0.76)) {
                            submenuOpen = true
                        }
                    }
            }
        }
    }

    // MARK: - 行

    private func optionRow(
        label: String,
        selected: Bool,
        showCheck: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.shared.select()
            action()
        } label: {
            HStack(spacing: 8) {
                Text(label)
                    .font(.system(size: 15, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? colors.primary : colors.onSurface)
                Spacer(minLength: 0)
                if showCheck && selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colors.primary)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 42)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 一级可展开行：右侧右箭头，展开时顺时针转 90°（→ 变 ↓）；展开期间原行隐藏，由二级首行原位覆盖。
    private func groupHeader(_ group: FilterMenuGroup, title: String, summary: String) -> some View {
        Button {
            Haptics.shared.impact(.light)
            expanded = group
        } label: {
            groupRowLabel(title: title, summary: summary, arrowDegrees: expanded == group ? 90 : 0)
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: FilterGroupFrameKey.self,
                            value: [group.rawValue: proxy.frame(in: .named("searchFilterMenu"))]
                        )
                    }
                )
        }
        .buttonStyle(.plain)
        // 二级展开时隐藏（由内容一致的二级首行原位覆盖）；收起时随二级面板交叉淡化回来。
        .opacity(submenuGroup == group && submenuOpen ? 0 : 1)
        .allowsHitTesting(submenuGroup != group)
    }

    /// 二级首行（就是被展开的分组本身）：点它收起二级。
    private func submenuHeader(title: String, summary: String) -> some View {
        Button {
            Haptics.shared.impact(.light)
            collapseSubmenu()
        } label: {
            groupRowLabel(title: title, summary: summary, arrowDegrees: 90)
        }
        .buttonStyle(.plain)
    }

    private func groupRowLabel(title: String, summary: String, arrowDegrees: Double) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                Text(summary)
                    .font(.system(size: 12))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(colors.onSurfaceVariant)
                .rotationEffect(.degrees(arrowDegrees))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }

    private func collapseSubmenu() {
        // 不包外层动画：收起曲线由 handleExpandedChange 统一驱动，避免与外部 transaction 叠加造成掉帧。
        expanded = nil
    }

    private var divider: some View {
        Rectangle()
            .fill(colors.onSurface.opacity(0.08))
            .frame(height: 0.5)
            .padding(.horizontal, 12)
    }

    // MARK: - 二级子菜单

    /// 二级面板：锚定在被点行原位（首行与该行逐像素对齐），首行是分组本身 + 分隔线 + 子选项。
    private func submenuPanel(for group: FilterMenuGroup, anchor: CGRect) -> some View {
        let title: String
        let summary: String
        let options: [(Int, String)]
        let selected: Int
        let onPick: (Int) -> Void
        switch group {
        case .bookmarks:
            title = I18n.t("收藏筛选")
            summary = SearchRules.levelLabel(minBookmarks)
            options = SearchRules.bookmarkLevels.map { ($0, SearchRules.levelLabel($0)) }
            selected = minBookmarks
            onPick = onMinBookmarks
        case .views:
            title = I18n.t("浏览筛选")
            summary = minViews > 0 ? "≥ \(minViews)" : I18n.t("不限")
            options = SearchRules.viewLevels.map { ($0, SearchRules.levelLabel($0)) }
            selected = minViews
            onPick = onMinViews
        case .period:
            title = I18n.t("时间范围")
            summary = Self.periodLabel(period)
            options = [
                (SearchPeriod.all, I18n.t("全部时间")),
                (SearchPeriod.week, I18n.t("最近一周")),
                (SearchPeriod.month, I18n.t("最近一月")),
                (SearchPeriod.year, I18n.t("最近一年")),
            ]
            selected = period
            onPick = onPeriod
        }
        // 面板自身也有 8pt 上下内边距；往回补 8pt 让首行与被隐藏的一级行重合。
        let topY = max(0, anchor.minY - 8)
        let maxHeight = max(120, availableHeight - topY - 12)
        // 二级面板是浮层子视图，不能沿用一级面板的高度提案：按固定行高算准高度，超屏才滚动。
        let contentHeight = 8 + 56 + 0.5 + CGFloat(options.count) * 42 + 8
        let panelHeight = min(contentHeight, maxHeight)
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                submenuHeader(title: title, summary: summary)
                divider
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                    optionRow(label: option.1, selected: selected == option.0) {
                        onPick(option.0)
                    }
                }
            }
            .padding(.vertical, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: panelHeight, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .liquidGlass(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .shadow(color: Color.black.opacity(0.16), radius: 16, x: 0, y: 8)
        .frame(maxWidth: .infinity)
        // 与主菜单弹出 / 设置里系统菜单一致：展开从被点行位置弹性放大 + 淡入（略带回弹），
        // 收起只轻微缩到 0.93 并快速淡出，避免关闭时大幅缩水显得生硬。
        .scaleEffect(submenuOpen ? 1 : (submenuClosing ? 0.93 : 0.74), anchor: .top)
        .opacity(submenuOpen ? 1 : 0)
        .offset(y: topY + (submenuOpen ? 0 : (submenuClosing ? 4 : 12)))
    }
}

extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0, !isEmpty else { return [] }
        return stride(from: 0, to: count, by: size).map { start in
            Array(self[start..<Swift.min(start + size, count)])
        }
    }
}
