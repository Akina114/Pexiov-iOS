import Foundation

/// 搜索筛选 / 翻页的纯规则（无 UI 依赖，可直接单测）。
/// PixivRepository.searchFiltered 的循环条件全部委托这里，行为与 Android 原版一致。
public enum SearchRules {

    /// 一页结果不足这个条数（app-api 30 条 / 网页 36 条一页）视为最后一页。
    public static let MIN_PAGE_SIZE = 20

    /// 最低收藏数档位，0 = 不限；对齐 Android 原版 `BOOKMARK_LEVELS`。
    public static let bookmarkLevels = [0, 250, 500, 1000, 5000, 10000, 50000, 100000]
    /// 最低浏览量档位，0 = 不限。
    public static let viewLevels = [0, 1000, 5000, 10000]

    /// 门槛短标签：0 = 不限，整万折成「N万+」，其余「N+」。
    public static func levelLabel(_ level: Int) -> String {
        if level <= 0 { return L10n.searchAny }
        if level % 10000 == 0 { return L10n.searchN0k(String(level / 10000)) }
        return "\(level)+"
    }

    /// 收藏数、浏览量同时达标，且包含全部 requiredTags（混合搜索里的 #标签）才保留。
    public static func matches(
        _ illust: Illust,
        minBookmarks: Int,
        minViews: Int,
        requiredTags: [String] = []
    ) -> Bool {
        guard illust.bookmarkCount >= minBookmarks, illust.viewCount >= minViews else { return false }
        guard !requiredTags.isEmpty else { return true }
        let own = Set(illust.tags.map { $0.lowercased() })
        return requiredTags.allSatisfy { own.contains($0.lowercased()) }
    }

    /// 实际翻页预算：无门槛只取 1 页；有门槛或标签筛选时限制在 1..10（requested 可超 10，会被压回）。
    public static func pageBudget(
        minBookmarks: Int,
        minViews: Int,
        requested: Int,
        hasTagFilter: Bool = false
    ) -> Int {
        if minBookmarks > 0 || minViews > 0 || hasTagFilter {
            return min(max(requested, 1), 10)
        }
        return 1
    }

    /// 把一页里达标且没见过的作品追加进 out（保持页内顺序），返回实际新增条数。
    @discardableResult
    public static func appendFiltered(
        _ out: inout [Illust],
        seen: inout Set<Int64>,
        batch: [Illust],
        minBookmarks: Int,
        minViews: Int,
        requiredTags: [String] = []
    ) -> Int {
        var added = 0
        for item in batch {
            if matches(item, minBookmarks: minBookmarks, minViews: minViews, requiredTags: requiredTags),
               seen.insert(item.id).inserted {
                out.append(item)
                added += 1
            }
        }
        return added
    }

    /// 小说搜索的混合 #标签过滤 + 去重追加。
    @discardableResult
    public static func appendFilteredNovels(
        _ out: inout [Novel],
        seen: inout Set<Int64>,
        batch: [Novel],
        requiredTags: [String] = []
    ) -> Int {
        var added = 0
        for item in batch where seen.insert(item.id).inserted {
            if !requiredTags.isEmpty {
                let own = Set(item.tags.map { $0.lowercased() })
                guard requiredTags.allSatisfy({ own.contains($0.lowercased()) }) else { continue }
            }
            out.append(item)
            added += 1
        }
        return added
    }

    /// 这一页是不是最后一页。
    public static func isLastPage(_ batchSize: Int) -> Bool {
        batchSize < MIN_PAGE_SIZE
    }
}
