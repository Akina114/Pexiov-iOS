import Foundation
import PexiovCore

/// 本地星标 + 账号收藏（对应 Android 原版 `data/FavoritesStore.kt`）：
/// 设备星标沿用原偏好文件；手动导入的公开收藏按 UID 隔离，账号私密收藏和标签不写入偏好。
/// 星形只表示本地收藏；浏览云端列表不会把私密作品自动加入本机。
@MainActor
final class FavoritesStore: ObservableObject {
    static let shared = FavoritesStore()

    struct BookmarkEdit: Identifiable, Equatable {
        let id = UUID()
        let owner: Int64
        let work: Illust
    }

    @Published private(set) var device: [Illust]
    @Published private(set) var copies: [Int64: [Illust]]
    @Published private(set) var unconfirmed: Set<String>
    @Published private(set) var accountRevision: Int64 = 0
    @Published private(set) var editor: BookmarkEdit?
    @Published private(set) var pendingIDs: Set<Int64> = []
    @Published private(set) var noticeText: String?
    @Published private(set) var accountEpoch: Int = 0

    private let defaults = UserDefaults.standard
    private var pendingTasks: [Int64: Task<Void, Never>] = [:]
    private var noticeTask: Task<Void, Never>?
    private var revision: Int64 = 0
    private var seenOwner: Int64 = 0
    private var syncInProgress = false

    private init() {
        device = []
        copies = [:]
        unconfirmed = []
        load()
    }

    // MARK: - 账号与本地列表

    /// 当前登录账号 UID；未登录为 0。
    var currentOwner: Int64 {
        let auth = AuthManager.shared
        return auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
    }

    /// 当前账号的公开收藏快照 + 本地星标（按 id 去重，快照在前）。
    var items: [Illust] {
        let owner = currentOwner
        guard owner > 0 else { return device }
        var seen = Set<Int64>()
        return ((copies[owner] ?? []) + device).filter { seen.insert($0.id).inserted }
    }

    func contains(_ id: Int64) -> Bool {
        if device.contains(where: { $0.id == id }) { return true }
        let owner = currentOwner
        guard owner > 0 else { return false }
        return copies[owner]?.contains(where: { $0.id == id }) == true
    }

    func syncing(_ id: Int64) -> Bool {
        pendingIDs.contains(id)
    }

    func needsRetry(_ id: Int64) -> Bool {
        let owner = currentOwner
        guard owner > 0, !syncing(id) else { return false }
        return unconfirmed.contains("\(owner)/\(id)")
    }

    func resetAccount(_ owner: Int64? = nil) {
        let target = owner ?? currentOwner
        guard target == currentOwner else { return }
        if editor?.owner != target { editor = nil }
        if seenOwner != target {
            pendingTasks.values.forEach { $0.cancel() }
            pendingTasks.removeAll()
            pendingIDs.removeAll()
            seenOwner = target
            accountEpoch += 1
            revision += 1
        }
    }

    // MARK: - 星标切换 / 同步

    func toggle(_ illust: Illust) {
        guard illust.id > 0, editor == nil else { return }
        let owner = currentOwner
        resetAccount(owner)
        if syncing(illust.id) {
            notify(I18n.t("这幅作品正在同步喵"))
            return
        }
        if contains(illust.id) {
            removeLocal(owner: owner, id: illust.id)
            if owner > 0 { notify(I18n.t("已移除本地星标，pixiv 收藏不变")) }
            return
        }
        saveDevice([illust] + device.filter { $0.id != illust.id })
        if owner > 0 { syncOne(owner: owner, id: illust.id) }
    }

    func retry(owner: Int64, id: Int64) {
        guard owner == currentOwner, needsRetry(id), contains(id), editor == nil else { return }
        syncOne(owner: owner, id: id)
    }

    private func syncOne(owner: Int64, id: Int64) {
        guard owner > 0, owner == currentOwner, !syncing(id) else { return }
        let key = "\(owner)/\(id)"
        rememberUnconfirmed(unconfirmed.union([key]))
        revision += 1
        pendingIDs.insert(id)
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            var mayHaveChanged = false
            do {
                let detail = try await BookmarkService.shared.detail(account: owner, id: id)
                if detail.saved == nil {
                    mayHaveChanged = true
                    try await BookmarkService.shared.change(
                        account: owner,
                        id: id,
                        original: nil,
                        target: BookmarkSelection(visibility: .private, tags: [])
                    )
                    if owner == self.currentOwner {
                        self.rememberUnconfirmed(self.unconfirmed.subtracting([key]))
                        self.notify(I18n.t("已存到本地和 pixiv 私密收藏"))
                    }
                } else if owner == self.currentOwner {
                    self.rememberUnconfirmed(self.unconfirmed.subtracting([key]))
                    self.notify(I18n.t("已存到本地，原收藏和标签不变"))
                }
            } catch is CancellationError {
                // 切换账号或退出登录时取消，提示与状态已由 resetAccount 清理。
            } catch {
                if owner == self.currentOwner, self.contains(id) {
                    self.notify(I18n.t("已存到本地，pixiv 同步未确认，可在本地星标重试"))
                }
            }
            if self.pendingTasks[id] != nil {
                self.pendingTasks.removeValue(forKey: id)
                self.pendingIDs.remove(id)
                if mayHaveChanged { self.accountRevision += 1 }
                self.revision += 1
            }
        }
        pendingTasks[id] = task
    }

    private func removeLocal(owner: Int64, id: Int64) {
        guard owner == currentOwner, !syncing(id) else { return }
        rememberUnconfirmed(unconfirmed.filter { !$0.hasSuffix("/\(id)") })
        revision += 1
        dropCopy(owner: owner, id: id)
        if device.contains(where: { $0.id == id }) {
            saveDevice(device.filter { $0.id != id })
        }
    }

    // MARK: - 收藏编辑（公开 / 私密 / 标签）

    func edit(_ illust: Illust) {
        let owner = currentOwner
        resetAccount(owner)
        if owner <= 0 {
            notify(I18n.t("登录后，长按就能选公开或私密喵"))
            return
        }
        if editor == nil {
            editor = BookmarkEdit(owner: owner, work: illust)
        }
    }

    func dismiss(_ edit: BookmarkEdit) {
        if editor?.id == edit.id { editor = nil }
    }

    func inspect(_ edit: BookmarkEdit) async throws -> BookmarkDetail {
        if let task = pendingTasks[edit.work.id] {
            await task.value
        }
        guard editor?.id == edit.id else { throw PixivError.message(I18n.t("收藏编辑已关闭")) }
        try checkOwner(edit.owner)
        let result = try await BookmarkService.shared.detail(account: edit.owner, id: edit.work.id)
        try record(edit, saved: result.saved)
        return result
    }

    func submit(_ edit: BookmarkEdit, original: BookmarkSelection?, target: BookmarkSelection?) async throws {
        guard editor?.id == edit.id else { throw PixivError.message(I18n.t("收藏编辑已关闭")) }
        do {
            try await BookmarkService.shared.change(
                account: edit.owner,
                id: edit.work.id,
                original: original,
                target: target
            )
            try record(edit, saved: target)
            if target == nil {
                rememberUnconfirmed(unconfirmed.subtracting(["\(edit.owner)/\(edit.work.id)"]))
            }
        } catch {
            if edit.owner == currentOwner {
                accountRevision += 1
                revision += 1
            }
            throw error
        }
        if edit.owner == currentOwner {
            accountRevision += 1
            revision += 1
        }
    }

    private func checkOwner(_ account: Int64) throws {
        guard account > 0, account == currentOwner else {
            throw PixivError.message(I18n.t("账号已切换或已退出登录"))
        }
    }

    private func record(_ edit: BookmarkEdit, saved: BookmarkSelection?) throws {
        try checkOwner(edit.owner)
        guard editor?.id == edit.id else { throw PixivError.message(I18n.t("收藏编辑已关闭")) }
        resetAccount(edit.owner)
        if saved != nil {
            rememberUnconfirmed(unconfirmed.subtracting(["\(edit.owner)/\(edit.work.id)"]))
        }
        if saved?.visibility != .public {
            dropCopy(owner: edit.owner, id: edit.work.id)
        }
    }

    // MARK: - 下拉同步公开收藏

    /// 仅下拉公开收藏。分页失败、切号、并行编辑或取消时都不发布部分结果。返回本次读取到的去重作品数。
    func syncPublic() async -> Result<Int, Error> {
        guard !syncInProgress else { return .failure(PixivError.message(I18n.t("正在同步收藏"))) }
        syncInProgress = true
        defer { syncInProgress = false }
        let owner = currentOwner
        guard owner > 0 else { return .failure(PixivError.message(I18n.t("请先登录 pixiv"))) }
        guard editor == nil else { return .failure(PixivError.message(I18n.t("请先关闭收藏编辑"))) }
        guard pendingTasks.isEmpty else { return .failure(PixivError.message(I18n.t("有收藏正在同步，稍后再试"))) }
        let version = revision
        let before = copies
        let query = BookmarkQuery(owner: owner, visibility: .public)
        do {
            var unique: [Int64: Illust] = [:]
            var order: [Int64] = []
            var cursor: BookmarkCursor?
            var seen = Set<BookmarkCursor>()
            while true {
                try Task.checkCancellation()
                let page = try await BookmarkService.shared.works(account: owner, query: query, cursor: cursor)
                for item in page.items where unique[item.id] == nil {
                    unique[item.id] = item
                    order.append(item.id)
                }
                guard let next = page.next else { break }
                guard seen.insert(next).inserted else {
                    throw PixivError.message(I18n.t("收藏分页游标重复"))
                }
                cursor = next
            }
            try Task.checkCancellation()
            guard owner == currentOwner, version == revision, editor == nil, before == copies else {
                return .failure(PixivError.message(I18n.t("收藏状态已变化，请重试")))
            }
            let works = order.compactMap { unique[$0] }
            var updated = copies
            if works.isEmpty {
                updated.removeValue(forKey: owner)
            } else {
                updated[owner] = works
            }
            persistCopies(updated)
            copies = updated
            if !unconfirmed.isEmpty {
                let keys = Set(works.map { "\(owner)/\($0.id)" })
                rememberUnconfirmed(unconfirmed.subtracting(keys))
            }
            revision += 1
            return .success(works.count)
        } catch is CancellationError {
            return .failure(CancellationError())
        } catch {
            return .failure(error)
        }
    }

    // MARK: - 持久化

    private func load() {
        device = Self.decodeIllustList(defaults.data(forKey: PrefsKeys.favoritesItems))
        if let data = defaults.data(forKey: PrefsKeys.bookmarkCopies),
           let raw = try? JSONDecoder().decode([String: [Illust]].self, from: data) {
            var loaded: [Int64: [Illust]] = [:]
            for (key, value) in raw {
                guard let uid = Int64(key), uid > 0 else { continue }
                var seen = Set<Int64>()
                loaded[uid] = value.filter { $0.id > 0 && seen.insert($0.id).inserted }
            }
            copies = loaded
        } else {
            copies = [:]
        }
        unconfirmed = Set(defaults.stringArray(forKey: PrefsKeys.bookmarkUnconfirmed) ?? [])
    }

    private func saveDevice(_ value: [Illust]) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: PrefsKeys.favoritesItems)
        }
        device = value
    }

    private func persistCopies(_ value: [Int64: [Illust]]) {
        let raw = Dictionary(uniqueKeysWithValues: value.map { (String($0.key), $0.value) })
        if let data = try? JSONEncoder().encode(raw) {
            defaults.set(data, forKey: PrefsKeys.bookmarkCopies)
        }
    }

    private func rememberUnconfirmed(_ next: Set<String>) {
        guard next != unconfirmed else { return }
        defaults.set(Array(next), forKey: PrefsKeys.bookmarkUnconfirmed)
        unconfirmed = next
    }

    private func dropCopy(owner: Int64, id: Int64) {
        guard let list = copies[owner], list.contains(where: { $0.id == id }) else { return }
        var updated = copies
        updated[owner] = list.filter { $0.id != id }
        persistCopies(updated)
        copies = updated
    }

    private func notify(_ message: String) {
        noticeText = message
        noticeTask?.cancel()
        noticeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            self?.noticeText = nil
        }
    }

    private static func decodeIllustList(_ data: Data?) -> [Illust] {
        guard let data else { return [] }
        let decoder = JSONDecoder()
        if let list = try? decoder.decode([Illust].self, from: data) {
            var seen = Set<Int64>()
            return list.filter { $0.id > 0 && seen.insert($0.id).inserted }
        }
        guard let raw = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [Any] else {
            return []
        }
        var seen = Set<Int64>()
        var result: [Illust] = []
        for element in raw {
            guard let itemData = try? JSONSerialization.data(withJSONObject: element),
                  let work = try? decoder.decode(Illust.self, from: itemData),
                  work.id > 0, seen.insert(work.id).inserted else { continue }
            result.append(work)
        }
        return result
    }
}

/// 账号收藏列表分页状态（对应原版 `BookmarkPages`）：
/// 失败保留已读页与游标，重试不重复追加；切换筛选条件时丢弃迟到响应。
@MainActor
final class BookmarkWorksModel: ObservableObject {
    @Published private(set) var items: [Illust] = []
    @Published private(set) var loading = false
    @Published private(set) var failed = false
    @Published private(set) var loaded = false

    private var next: BookmarkCursor?
    private var started = false
    private var generation = 0
    private var query: BookmarkQuery?

    var hasMore: Bool {
        query != nil && !loading && (!started || next != nil)
    }

    func configure(query: BookmarkQuery?) {
        self.query = query
        generation += 1
        items = []
        next = nil
        loading = false
        failed = false
        loaded = false
        started = false
    }

    func loadMore() async {
        guard let query, query.owner > 0 else { return }
        let owner = query.owner
        if loading { return }
        if started && next == nil { return }
        let token = generation
        loading = true
        failed = false
        do {
            let page = try await BookmarkService.shared.works(account: owner, query: query, cursor: next)
            guard token == generation else { return }
            var seen = Set(items.map(\.id))
            var merged = items
            for item in page.items where seen.insert(item.id).inserted {
                merged.append(item)
            }
            items = merged
            next = page.next
            started = true
            loaded = true
        } catch is CancellationError {
            // 条件切换后由 generation 丢弃
        } catch {
            guard token == generation else { return }
            failed = true
        }
        if token == generation {
            loading = false
        }
    }
}
