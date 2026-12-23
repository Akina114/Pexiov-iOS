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
        return (columns >= 4 ? 48 : 76) * scale
    }

    static func tileHeight(_ illust: Illust, columnWidth: CGFloat, rowScale: Int, columns: Int) -> CGFloat {
        columnWidth / tileRatio(illust) + tileBandHeight(rowScale: rowScale, columns: columns)
    }
}

/// 瀑布流分桶缓存：按「作品 id 序列 + 列数 + 可用宽度 + 间距 + 行高系数」复用上次的分桶结果，
/// 避免列表 body 重算时每次都重新分配（O(n × 列数)）。
/// 桶里存的是原列表下标，取元素时始终读当前 items，不会返回旧副本。
@MainActor
private final class MasonryLayoutCache {
    struct Entry: Identifiable {
        let index: Int
        let id: Int64
    }

    private var ids: [Int64] = []
    private var columns = 0
    private var availableWidth: CGFloat = -1
    private var spacing: CGFloat = -1
    private var rowScale = -1
    private var cachedBuckets: [[Entry]] = []

    func buckets(
        items: [Illust],
        columns: Int,
        availableWidth: CGFloat,
        spacing: CGFloat,
        rowScale: Int
    ) -> [[Entry]] {
        let nextIds = items.map(\.id)
        if nextIds == ids,
           columns == self.columns,
           availableWidth == self.availableWidth,
           spacing == self.spacing,
           rowScale == self.rowScale {
            return cachedBuckets
        }
        let cols = max(columns, 1)
        let colW = Masonry.columnWidth(availableWidth: availableWidth, columns: cols, spacing: spacing)
        var heights = [CGFloat](repeating: 0, count: cols)
        var buckets = [[Entry]](repeating: [], count: cols)
        for (index, illust) in items.enumerated() {
            var best = 0
            for i in 1..<cols where heights[i] < heights[best] - 0.01 {
                best = i
            }
            buckets[best].append(Entry(index: index, id: illust.id))
            heights[best] += Masonry.tileHeight(illust, columnWidth: colW, rowScale: rowScale, columns: cols) + spacing
        }
        ids = nextIds
        self.columns = columns
        self.availableWidth = availableWidth
        self.spacing = spacing
        self.rowScale = rowScale
        cachedBuckets = buckets
        return buckets
    }
}

@MainActor
struct MasonryGrid<Cell: View>: View {
    let items: [Illust]
    let columns: Int
    let availableWidth: CGFloat
    var spacing: CGFloat = 10
    var rowScale: Int = 1
    let content: (Illust) -> Cell

    @State private var layoutCache = MasonryLayoutCache()

    init(
        items: [Illust],
        columns: Int,
        availableWidth: CGFloat,
        spacing: CGFloat = 10,
        rowScale: Int = 1,
        @ViewBuilder content: @escaping (Illust) -> Cell
    ) {
        self.items = items
        self.columns = columns
        self.availableWidth = availableWidth
        self.spacing = spacing
        self.rowScale = rowScale
        self.content = content
    }

    var body: some View {
        let colW = Masonry.columnWidth(availableWidth: availableWidth, columns: columns, spacing: spacing)
        let buckets = layoutCache.buckets(
            items: items,
            columns: columns,
            availableWidth: availableWidth,
            spacing: spacing,
            rowScale: rowScale
        )
        HStack(alignment: .top, spacing: spacing) {
            ForEach(buckets.indices, id: \.self) { column in
                LazyVStack(spacing: spacing) {
                    ForEach(buckets[column]) { entry in
                        content(items[entry.index])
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
