import Combine
import Foundation
import PexiovCore

/// 本地星标存储（对应 Android 原版 `data/FavoritesStore.kt`）；登录后可与账号收藏合并。
@MainActor
final class FavoritesStore: ObservableObject {
    static let shared = FavoritesStore()

    @Published private(set) var items: [Illust] = []
    private let defaults = UserDefaults.standard
    private let key = PrefsKeys.favoritesItems

    private init() {
        load()
    }

    private func load() {
        guard let data = defaults.data(forKey: key) else {
            items = []
            return
        }
        items = (try? JSONDecoder().decode([Illust].self, from: data)) ?? []
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: key)
        }
    }

    func contains(_ id: Int64) -> Bool {
        items.contains { $0.id == id }
    }

    func toggle(_ illust: Illust) {
        if contains(illust.id) {
            items.removeAll { $0.id == illust.id }
        } else {
            items.insert(illust, at: 0)
        }
        persist()
    }

    /// 账号收藏合并进本地（按 id 去重，账号的在前）。
    func mergeFromAccount(_ remote: [Illust]) {
        var seen = Set<Int64>()
        items = (remote + items).filter { seen.insert($0.id).inserted }
        persist()
    }
}

/// 搜索历史：去重、最新在前、上限 30 条，可单条删除（对应 `data/SearchHistory.kt`）。
@MainActor
final class SearchHistory: ObservableObject {
    static let shared = SearchHistory()

    @Published private(set) var items: [String] = []
    private let defaults = UserDefaults.standard
    private let key = PrefsKeys.searchHistoryItems

    private init() {
        load()
    }

    private func load() {
        guard let data = defaults.data(forKey: key) else {
            items = []
            return
        }
        items = (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: key)
        }
    }

    func add(_ word: String) {
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        if w.isEmpty { return }
        items = Array(([w] + items.filter { $0 != w }).prefix(30))
        persist()
    }

    func remove(_ word: String) {
        items = items.filter { $0 != word }
        persist()
    }

    func clear() {
        items = []
        persist()
    }
}

/// 搜索页状态放在单例里：详情页盖上来时二级页会重建，回来文字与结果都还在（对应 `SearchSession`）。
@MainActor
final class SearchSession: ObservableObject {
    static let shared = SearchSession()

    @Published var query = ""
    /// 从其它页面带过来的待搜索词（如排行页点了热门标签）。
    @Published var pendingQuery: String?
    @Published var lastQuery = ""
    @Published var searched = false
    @Published var results: [Illust] = []
    @Published var users: [PixivUser] = []
    @Published var novels: [Novel] = []
    @Published var page = 1
    @Published var endReached = false
    /// 会员热度分页游标（响应 next_url）；非会员/日期序为 nil。
    @Published var nextUrl: String?
    @Published var error: String?
    /// 0 作品 / 1 画师 / 2 小说。
    @Published var searchType = 0
    /// 本次搜索使用的时间范围（yyyy-MM-dd），翻页时沿用同一组日期，避免跨天不一致。
    var rangeStart: String?
    var rangeEnd: String?

    private init() {}

    func resetResults() {
        searched = false
        lastQuery = ""
        results = []
        users = []
        novels = []
        error = nil
        page = 1
        endReached = false
        nextUrl = nil
        rangeStart = nil
        rangeEnd = nil
    }

    /// 退出搜索页（回主页）时清空，下次进来是干净的空输入框。
    func clearOnLeave() {
        query = ""
        resetResults()
    }
}
