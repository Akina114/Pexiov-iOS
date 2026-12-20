import SwiftUI
import PexiovCore

/// 非对称瀑布流排布工具：按「最短列优先」把作品分到各列（等价 LazyVerticalStaggeredGrid 行为）。
enum Masonry {
    static func columnWidth(availableWidth: CGFloat, columns: Int, spacing: CGFloat) -> CGFloat {
        let cols = CGFloat(max(columns, 1))
        return max(1, (availableWidth - spacing * (cols - 1)) / cols)
    }

    static func distribute<T>(
        _ items: [T],
        columns: Int,
        availableWidth: CGFloat,
        spacing: CGFloat,
        heightFor: (T, CGFloat) -> CGFloat
    ) -> [[T]] {
        let cols = max(columns, 1)
        let colW = columnWidth(availableWidth: availableWidth, columns: cols, spacing: spacing)
        var heights = [CGFloat](repeating: 0, count: cols)
        var buckets = [[T]](repeating: [], count: cols)
        for item in items {
            var best = 0
            for i in 1..<cols where heights[i] < heights[best] - 0.01 {
                best = i
            }
            buckets[best].append(item)
            heights[best] += heightFor(item, colW) + spacing
        }
        return buckets
    }

    static func tileRatio(_ illust: Illust) -> CGFloat {
        if illust.width > 0 && illust.height > 0 {
            return min(max(CGFloat(illust.width) / CGFloat(illust.height), 0.2), 5.0)
        }
        return 0.75
    }

    static func tileBandHeight(rowScale: Int, columns: Int) -> CGFloat {
        let scale: CGFloat = rowScale == 0 ? 0.85 : (rowScale == 2 ? 1.2 : 1.0)
        return (columns >= 4 ? 42 : 54) * scale
    }

    static func tileHeight(_ illust: Illust, columnWidth: CGFloat, rowScale: Int, columns: Int) -> CGFloat {
        columnWidth / tileRatio(illust) + tileBandHeight(rowScale: rowScale, columns: columns)
    }
}

@MainActor
struct MasonryGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    let columns: Int
    let availableWidth: CGFloat
    var spacing: CGFloat = 10
    let heightFor: (Item, CGFloat) -> CGFloat
    let content: (Item) -> Cell

    init(
        items: [Item],
        columns: Int,
        availableWidth: CGFloat,
        spacing: CGFloat = 10,
        heightFor: @escaping (Item, CGFloat) -> CGFloat,
        @ViewBuilder content: @escaping (Item) -> Cell
    ) {
        self.items = items
        self.columns = columns
        self.availableWidth = availableWidth
        self.spacing = spacing
        self.heightFor = heightFor
        self.content = content
    }

    var body: some View {
        let colW = Masonry.columnWidth(availableWidth: availableWidth, columns: columns, spacing: spacing)
        let buckets = Masonry.distribute(
            items,
            columns: columns,
            availableWidth: availableWidth,
            spacing: spacing
        ) { item, _ in
            heightFor(item, colW)
        }
        HStack(alignment: .top, spacing: spacing) {
            ForEach(Array(buckets.enumerated()), id: \.offset) { _, bucket in
                LazyVStack(spacing: spacing) {
                    ForEach(bucket) { item in
                        content(item)
                    }
                }
                .frame(width: colW)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 首屏未回来时的占位网格（列数 × 4 个灰卡）。
@MainActor
struct SkeletonGrid: View {
    let columns: Int
    var rowsPerColumn: Int = 4

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(0..<max(columns, 1), id: \.self) { _ in
                VStack(spacing: 10) {
                    ForEach(0..<rowsPerColumn, id: \.self) { _ in
                        TileSkeleton()
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}
