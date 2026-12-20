import SwiftUI
import PexiovCore

/// 热门标签墙中的一块（按 8 个一组、四列，每列上下两格高度互补，整块上下边缘齐平）。
@MainActor
struct TagBlock: View {
    let tags: [RecommendedTag]
    let availableWidth: CGFloat
    let onPickTag: (String) -> Void

    @ObservedObject private var auth = AuthManager.shared
    @Environment(\.pexiovColors) private var colors

    private static let blockFraction: CGFloat = 1.8
    private static let spacing: CGFloat = 8

    private func topFraction(_ column: Int) -> CGFloat {
        switch column % 4 {
        case 0: return 0.86
        case 1: return 0.94
        case 2: return 0.82
        default: return 0.90
        }
    }

    var body: some View {
        let colW = max(1, (availableWidth - Self.spacing * 3) / 4)
        let bandHeight = Self.blockFraction * colW + Self.spacing
        VStack(alignment: .leading, spacing: 8) {
            SmallTitle(text: auth.isLoggedIn ? "热门标签" : "推荐标签")
            ForEach(Array(tags.chunked(into: 8).enumerated()), id: \.offset) { _, chunk in
                HStack(alignment: .top, spacing: Self.spacing) {
                    ForEach(0..<4, id: \.self) { col in
                        let topTag = chunk.indices.contains(col) ? chunk[col] : nil
                        let bottomTag = chunk.indices.contains(col + 4) ? chunk[col + 4] : nil
                        let topFrac = topFraction(col)
                        let topHeight = topFrac * colW
                        let bottomHeight = max(1, (Self.blockFraction - topFrac) * colW)
                        VStack(spacing: Self.spacing) {
                            if let topTag {
                                TagTile(tag: topTag) { onPickTag(topTag.tag) }
                                    .frame(width: colW, height: topHeight)
                            }
                            if let bottomTag {
                                TagTile(tag: bottomTag) { onPickTag(bottomTag.tag) }
                                    .frame(width: colW, height: bottomHeight)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(width: colW)
                    }
                }
                .frame(height: bandHeight, alignment: .top)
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

    @ObservedObject private var history = SearchHistory.shared
    @Environment(\.pexiovColors) private var colors

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 8, pinnedViews: [.sectionHeaders]) {
                Section {
                    if !history.items.isEmpty {
                        HStack(spacing: 8) {
                            SmallTitle(text: "搜索历史")
                            Spacer(minLength: 0)
                            FlatTextButton(text: "清空") {
                                history.clear()
                            }
                        }
                        .padding(.top, 8)
                        .padding(.leading, 4)

                        ForEach(history.items, id: \.self) { word in
                            NexioCard(cornerRadius: 20, padding: 0) {
                                HStack(spacing: 0) {
                                    Button {
                                        Haptics.shared.impact(.light)
                                        onPickTag(word)
                                    } label: {
                                        Text(word)
                                            .font(.system(size: 12))
                                            .foregroundStyle(colors.onSurface)
                                            .lineLimit(1)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.vertical, 12)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        Haptics.shared.impact(.light)
                                        history.remove(word)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(colors.onSurfaceVariant)
                                            .frame(width: 30, height: 30)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("删除这条历史")
                                }
                                .padding(.leading, 14)
                                .padding(.trailing, 4)
                                .padding(.vertical, 2)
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

/// 筛选选项：竖排单选行（miuix 设置行风格），行高压紧。
@MainActor
struct FilterChipRows: View {
    let options: [(Int, String)]
    let selected: Int
    let onSelect: (Int) -> Void

    @Environment(\.pexiovColors) private var colors

    var body: some View {
        NexioCard(cornerRadius: 20, padding: 0) {
            VStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                    let value = option.0
                    let label = option.1
                    Button {
                        Haptics.shared.select()
                        onSelect(value)
                    } label: {
                        HStack(spacing: 8) {
                            Text(label)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(colors.onSurface)
                            Spacer(minLength: 0)
                            if value == selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(colors.primary)
                                    .frame(width: 18, height: 18)
                            }
                        }
                        .padding(.leading, 16)
                        .padding(.trailing, 12)
                        .padding(.vertical, 6)
                        .frame(minHeight: 38)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }
}

/// 筛选弹层内容：选项区限高内部滚动，重置 / 应用按钮固定在下方。
@MainActor
struct FilterSheetView: View {
    @Binding var pendingBookmarks: Int
    @Binding var pendingViews: Int
    let onReset: () -> Void
    let onApply: () -> Void

    @Environment(\.pexiovColors) private var colors

    static let bookmarkFilters: [(Int, String)] = [
        (0, "不限"), (500, "500+"), (1000, "1000+"), (5000, "5000+"), (10000, "1万+"), (50000, "5万+"),
    ]
    static let viewFilters: [(Int, String)] = [
        (0, "不限"), (1000, "1000+"), (5000, "5000+"), (10000, "1万+"), (100000, "10万+"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("筛选")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .padding(.horizontal, 20)
                .padding(.top, 22)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    SmallTitle(text: "最低收藏数")
                    FilterChipRows(options: Self.bookmarkFilters, selected: pendingBookmarks) {
                        pendingBookmarks = $0
                    }
                    Spacer().frame(height: 4)
                    SmallTitle(text: "最低浏览量")
                    FilterChipRows(options: Self.viewFilters, selected: pendingViews) {
                        pendingViews = $0
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
            }
            .frame(maxHeight: 250)

            HStack(spacing: 12) {
                FlatTextButton(text: "重置", fullWidth: true) {
                    onReset()
                }
                FlatTextButton(text: "应用", primary: true, fullWidth: true) {
                    onApply()
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
