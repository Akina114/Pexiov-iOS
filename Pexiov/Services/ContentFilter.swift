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

    static func visible(_ list: [Illust]) -> [Illust] {
        list.filter(visible)
    }

    /// 分级：优先接口 `xRestrict`；缺失时退回标签兜底（R-18G / R-18）。
    static func rating(of illust: Illust) -> Int {
        if illust.xRestrict > 0 { return illust.xRestrict }
        if illust.tags.contains(where: { $0.caseInsensitiveCompare("R-18G") == .orderedSame }) { return 2 }
        if illust.tags.contains(where: { $0.caseInsensitiveCompare("R-18") == .orderedSame }) { return 1 }
        return 0
    }
}
