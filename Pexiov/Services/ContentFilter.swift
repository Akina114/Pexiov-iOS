import SwiftUI
import PexiovCore

/// 三态内容过滤（对应 Android 原版 `data/ContentFilter.kt`）：
/// R-18 / R-18G / AI 各一个开关，外加本地屏蔽，列表渲染前统一过一遍。
@MainActor
enum ContentFilter {

    static func visible(_ illust: Illust) -> Bool {
        if MuteStore.shared.hidden(id: illust.id, userId: illust.userId, tags: illust.tags) { return false }
        let settings = SettingsStore.shared
        if illust.aiType == 2 && !settings.showAi { return false }
        let rating = rating(of: illust)
        if rating >= 1 && !settings.r18Enabled { return false }
        if rating >= 2 && !settings.r18gEnabled { return false }
        return true
    }

    static func visible(_ novel: Novel) -> Bool {
        if MuteStore.shared.hidden(id: novel.id, userId: novel.userId, tags: novel.tags, novel: true) { return false }
        let settings = SettingsStore.shared
        let rating = rating(of: novel)
        if rating >= 1 && !settings.r18Enabled { return false }
        if rating >= 2 && !settings.r18gEnabled { return false }
        return true
    }

    /// 列表过滤的记忆化键：作品 id 序列 + 内容过滤设置 + 本地屏蔽规则版本。
    private struct VisibleKey: Equatable {
        var ids: [Int64]
        var showAi: Bool
        var r18Enabled: Bool
        var r18gEnabled: Bool
        var muteRevision: Int
    }

    private struct VisibleCache {
        var key: VisibleKey
        /// 命中时存原列表下标而不是作品值，保证返回的总是当前列表里的最新元素。
        var indices: [Int]
    }

    private static var visibleCache: VisibleCache?

    static func visible(_ list: [Illust]) -> [Illust] {
        if list.isEmpty { return [] }
        let settings = SettingsStore.shared
        let key = VisibleKey(
            ids: list.map(\.id),
            showAi: settings.showAi,
            r18Enabled: settings.r18Enabled,
            r18gEnabled: settings.r18gEnabled,
            muteRevision: MuteStore.shared.rulesRevision
        )
        if let cache = visibleCache, cache.key == key {
            return cache.indices.map { list[$0] }
        }
        var indices: [Int] = []
        indices.reserveCapacity(list.count)
        for (index, illust) in list.enumerated() where visible(illust) {
            indices.append(index)
        }
        visibleCache = VisibleCache(key: key, indices: indices)
        return indices.map { list[$0] }
    }

    /// 分级：优先接口 `xRestrict`；缺失时退回标签兜底（R-18G / R-18）。
    static func rating(of illust: Illust) -> Int {
        if illust.xRestrict > 0 { return illust.xRestrict }
        if illust.tags.contains(where: { $0.caseInsensitiveCompare("R-18G") == .orderedSame }) { return 2 }
        if illust.tags.contains(where: { $0.caseInsensitiveCompare("R-18") == .orderedSame }) { return 1 }
        return 0
    }

    /// 小说分级：优先接口 `xRestrict`，缺省时退回 R-18G / R-18 标签。
    static func rating(of novel: Novel) -> Int {
        if novel.xRestrict > 0 { return novel.xRestrict }
        if novel.tags.contains(where: { $0.caseInsensitiveCompare("R-18G") == .orderedSame }) { return 2 }
        if novel.tags.contains(where: { $0.caseInsensitiveCompare("R-18") == .orderedSame }) { return 1 }
        return 0
    }
}
