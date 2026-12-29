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
    @Published private(set) var privateCopies: [Int64: [Illust]]
    @Published private(set) var unconfirmed: Set<String>
    @Published private(set) var accountRevision: Int64 = 0
    @Published private(set) var editor: BookmarkEdit?
    @Published private(set) var pendingIDs: Set<Int64> = []
    @Published private(set) var noticeText: String?
    @Published private(set) var accountEpoch: Int = 0
    /// 本次会话里已从云端列表 / 收藏详情确认存在的作品 id（按账号隔离，不落盘）。
    @Published private(set) var cloudKnown: [Int64: Set<Int64>] = [:]
    /// 尚未同步到 pixiv 的本地星标 id（登录前收藏 / 首次迁移遗留）。
    @Published private(set) var pendingLocalUpload: Set<Int64> = []
    @Published private(set) var localStarsSyncing = false
    @Published private(set) var persistenceError: String?
    private var localSyncTask: Task<Void, Never>?

    private let defaults: UserDefaults
    private let snapshotStore: FavoritesSnapshotStore
    private let snapshotQueue = DispatchQueue(label: "com.nexio.pixiv.ios.favorites-snapshots", qos: .utility)
    private var pendingTasks: [Int64: Task<Void, Never>] = [:]
    private var pendingTaskTokens: [Int64: UUID] = [:]
    /// 测试注入书签详情 / 写入桩；生产为 nil，走 `BookmarkService`。
    var bookmarkDetailHandler: ((Int64, Int64) async throws -> BookmarkDetail)?
    var bookmarkChangeHandler: ((Int64, Int64, BookmarkSelection?, BookmarkSelection?) async throws -> Void)?
    private var noticeTask: Task<Void, Never>?
    private var revision: Int64 = 0
    private var seenOwner: Int64 = 0
    private var syncInProgress = false

    /// 默认读写共享收藏存档；测试可注入隔离的 UserDefaults 与临时快照目录。
    init(
        defaults: UserDefaults = .standard,
        snapshotStore: FavoritesSnapshotStore = FavoritesSnapshotStore(directory: FavoritesSnapshotStore.defaultDirectory)
    ) {
        self.defaults = defaults
        self.snapshotStore = snapshotStore
        device = []
        copies = [:]
        privateCopies = [:]
        unconfirmed = []
        load()
    }

    // MARK: - 账号与本地列表

    /// 当前登录账号 UID；未登录为 0。
    var currentOwner: Int64 {
        let auth = AuthManager.shared
        return auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
    }

    /// 当前账号的公开快照 + 私密快照 + 本地星标（按 id 去重，云端快照在前）。
    var items: [Illust] {
        let owner = currentOwner
        guard owner > 0 else { return device }
        var seen = Set<Int64>()
        return ((copies[owner] ?? []) + (privateCopies[owner] ?? []) + device).filter { seen.insert($0.id).inserted }
    }

    func contains(_ id: Int64) -> Bool {
        if device.contains(where: { $0.id == id }) { return true }
        let owner = currentOwner
        guard owner > 0 else { return false }
        if copies[owner]?.contains(where: { $0.id == id }) == true { return true }
        if privateCopies[owner]?.contains(where: { $0.id == id }) == true { return true }
        return cloudKnown[owner]?.contains(id) == true
    }

    /// 云端收藏列表/详情读到作品时同步给爱心状态。
    func noteCloudBookmarks(owner: Int64, ids: [Int64]) {
        addCloudKnown(owner: owner, ids: ids)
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
            pendingTaskTokens.removeAll()
            pendingIDs.removeAll()
            localSyncTask?.cancel()
            localSyncTask = nil
            localStarsSyncing = false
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
            notify(L10n.favoriteThisWorkIsSyncing)
            return
        }
        if contains(illust.id) {
            if owner > 0 {
                syncRemove(owner: owner, id: illust.id)
            } else {
                removeLocal(owner: owner, id: illust.id)
            }
            return
        }
        saveDevice([illust] + device.filter { $0.id != illust.id })
        if owner > 0 {
            syncOne(owner: owner, id: illust.id)
        } else {
            pendingLocalUpload.insert(illust.id)
            persistPending()
        }
        refreshMetadataIfNeeded(illust)
    }

    func retry(owner: Int64, id: Int64) {
        guard owner == currentOwner, needsRetry(id), contains(id), editor == nil else { return }
        syncOne(owner: owner, id: id)
    }

    /// 登录后把本地星标（登录前收藏 / 首次迁移遗留）补存为 pixiv 私密收藏；已有收藏保持原样和标签。
    func syncLocalStarsIfNeeded() {
        guard SettingsStore.shared.autoSyncFavorites else { return }
        let owner = currentOwner
        guard owner > 0, !localStarsSyncing else { return }
        let live = Set(device.map(\.id))
        let stale = pendingLocalUpload.subtracting(live)
        if !stale.isEmpty {
            pendingLocalUpload.subtract(stale)
            persistPending()
        }
        let ids = pendingLocalUpload.intersection(live).sorted()
        guard !ids.isEmpty else { return }
        localStarsSyncing = true
        localSyncTask?.cancel()
        localSyncTask = Task { @MainActor [weak self] in
            guard let self else { return }
            var synced = 0
            var failed = 0
            for (offset, id) in ids.enumerated() {
                guard !Task.isCancelled,
                      owner == self.currentOwner,
                      SettingsStore.shared.autoSyncFavorites,
                      self.device.contains(where: { $0.id == id }) else { break }
                do {
                    let detail = try await self.fetchBookmarkDetail(account: owner, id: id)
                    if detail.saved == nil {
                        try await self.applyBookmarkChange(
                            account: owner,
                            id: id,
                            original: nil,
                            target: BookmarkSelection(visibility: .private, tags: [])
                        )
                    }
                    self.addCloudKnown(owner: owner, id: id)
                    self.pendingLocalUpload.remove(id)
                    self.persistPending()
                    synced += 1
                } catch is CancellationError {
                    break
                } catch {
                    failed += 1
                }
                if offset < ids.count - 1 {
                    try? await Task.sleep(nanoseconds: 120_000_000)
                }
            }
            guard owner == self.currentOwner else { return }
            self.localStarsSyncing = false
            self.localSyncTask = nil
            if synced > 0 {
                self.accountRevision += 1
                self.revision += 1
            }
            if failed > 0 {
                self.notify(L10n.favoriteLocalFavoritesFailedToSync(failed))
            } else if synced > 0 {
                self.notify(L10n.favoriteSyncedLocalFavoritesToPixiv(String(describing: synced)))
            }
        }
    }

    func cancelLocalStarsSync() {
        localSyncTask?.cancel()
        localSyncTask = nil
        localStarsSyncing = false
    }

    private func syncOne(owner: Int64, id: Int64) {
        guard owner > 0, owner == currentOwner, !syncing(id) else { return }
        let key = "\(owner)/\(id)"
        rememberUnconfirmed(unconfirmed.union([key]))
        revision += 1
        pendingIDs.insert(id)
        let taskToken = UUID()
        pendingTaskTokens[id] = taskToken
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            var mayHaveChanged = false
            do {
                let detail = try await self.fetchBookmarkDetail(account: owner, id: id)
                if detail.saved == nil {
                    try await self.applyBookmarkChange(
                        account: owner,
                        id: id,
                        original: nil,
                        target: BookmarkSelection(visibility: .private, tags: [])
                    )
                    mayHaveChanged = true
                    if owner == self.currentOwner {
                        self.addCloudKnown(owner: owner, id: id)
                        self.pendingLocalUpload.remove(id)
                        self.persistPending()
                        self.rememberUnconfirmed(self.unconfirmed.subtracting([key]))
                        self.notify(L10n.favoriteSavedLocallyAndPrivatelyOn)
                    }
                } else if owner == self.currentOwner {
                    self.addCloudKnown(owner: owner, id: id)
                    self.pendingLocalUpload.remove(id)
                    self.persistPending()
                    self.rememberUnconfirmed(self.unconfirmed.subtracting([key]))
                    self.notify(L10n.favoriteSavedLocallyYourExistingBookmark)
                }
            } catch is CancellationError {
                // 切换账号或退出登录时取消，提示与状态已由 resetAccount 清理。
            } catch {
                if owner == self.currentOwner, self.contains(id) {
                    self.notify(L10n.favoriteSavedLocallyPixivSyncUnconfirmed)
                }
            }
            // 只有仍归属当前任务的条目才清理，防止切号后旧任务误删同 ID 新任务的跟踪状态。
            if self.pendingTaskTokens[id] == taskToken {
                self.pendingTasks.removeValue(forKey: id)
                self.pendingTaskTokens.removeValue(forKey: id)
                self.pendingIDs.remove(id)
                if mayHaveChanged { self.accountRevision += 1 }
                self.revision += 1
            }
        }
        pendingTasks[id] = task
    }

    /// 取消收藏：登录状态下先在 pixiv 删除 bookmark，确认成功后再退本地；失败保留本地并提示。
    private func syncRemove(owner: Int64, id: Int64) {
        guard owner > 0, owner == currentOwner, !syncing(id) else { return }
        pendingIDs.insert(id)
        revision += 1
        let key = "\(owner)/\(id)"
        let taskToken = UUID()
        pendingTaskTokens[id] = taskToken
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            var removed = false
            do {
                let detail = try await self.fetchBookmarkDetail(account: owner, id: id)
                if let saved = detail.saved {
                    try await self.applyBookmarkChange(
                        account: owner,
                        id: id,
                        original: saved,
                        target: nil
                    )
                }
                removed = true
            } catch is CancellationError {
            } catch {
                if owner == self.currentOwner {
                    self.notify(L10n.settingsSyncFailedExistingBookmarksWere)
                }
            }
            if self.pendingTaskTokens[id] == taskToken {
                self.pendingTasks.removeValue(forKey: id)
                self.pendingTaskTokens.removeValue(forKey: id)
                self.pendingIDs.remove(id)
                if removed, owner == self.currentOwner {
                    self.rememberUnconfirmed(self.unconfirmed.subtracting([key]))
                    self.removeLocal(owner: owner, id: id)
                    self.notify(L10n.favoriteRemovedFromFavorites)
                    self.accountRevision += 1
                }
                self.revision += 1
            }
        }
        pendingTasks[id] = task
    }

    private func fetchBookmarkDetail(account: Int64, id: Int64) async throws -> BookmarkDetail {
        if let bookmarkDetailHandler { return try await bookmarkDetailHandler(account, id) }
        let service = BookmarkService.shared
        return try await service.detail(account: account, id: id)
    }

    private func applyBookmarkChange(
        account: Int64,
        id: Int64,
        original: BookmarkSelection?,
        target: BookmarkSelection?
    ) async throws {
        if let bookmarkChangeHandler {
            return try await bookmarkChangeHandler(account, id, original, target)
        }
        let service = BookmarkService.shared
        try await service.change(
            account: account,
            id: id,
            original: original,
            target: target
        )
    }

    private func removeLocal(owner: Int64, id: Int64) {
        guard owner == currentOwner, !syncing(id) else { return }
        rememberUnconfirmed(unconfirmed.filter { !$0.hasSuffix("/\(id)") })
        revision += 1
        removeCloudKnown(owner: owner, id: id)
        pendingLocalUpload.remove(id)
        persistPending()
        dropCopy(owner: owner, id: id)
        dropPrivateCopy(owner: owner, id: id)
        if device.contains(where: { $0.id == id }) {
            saveDevice(device.filter { $0.id != id })
        }
    }

    // MARK: - 收藏编辑（公开 / 私密 / 标签）

    func edit(_ illust: Illust) {
        let owner = currentOwner
        resetAccount(owner)
        if owner <= 0 {
            notify(L10n.favoriteSignInThenHoldThe)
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
        guard editor?.id == edit.id else { throw PixivError.message(L10n.favoriteBookmarkEditingClosed) }
        try checkOwner(edit.owner)
        let result = try await self.fetchBookmarkDetail(account: edit.owner, id: edit.work.id)
        try record(edit, saved: result.saved)
        return result
    }

    func submit(_ edit: BookmarkEdit, original: BookmarkSelection?, target: BookmarkSelection?) async throws {
        guard editor?.id == edit.id else { throw PixivError.message(L10n.favoriteBookmarkEditingClosed) }
        do {
            try await self.applyBookmarkChange(
                account: edit.owner,
                id: edit.work.id,
                original: original,
                target: target
            )
            try record(edit, saved: target)
            applyLocalBookmark(edit: edit, target: target)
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
            throw PixivError.message(L10n.commonAccountChangedOrSignedOut)
        }
    }

    private func record(_ edit: BookmarkEdit, saved: BookmarkSelection?) throws {
        try checkOwner(edit.owner)
        guard editor?.id == edit.id else { throw PixivError.message(L10n.favoriteBookmarkEditingClosed) }
        resetAccount(edit.owner)
        if let saved {
            addCloudKnown(owner: edit.owner, id: edit.work.id)
            if saved.visibility == .public {
                saveCopy(owner: edit.owner, illust: edit.work)
                dropPrivateCopy(owner: edit.owner, id: edit.work.id)
            } else {
                savePrivateCopy(owner: edit.owner, illust: edit.work)
                dropCopy(owner: edit.owner, id: edit.work.id)
            }
            rememberUnconfirmed(unconfirmed.subtracting(["\(edit.owner)/\(edit.work.id)"]))
        } else {
            removeCloudKnown(owner: edit.owner, id: edit.work.id)
            dropCopy(owner: edit.owner, id: edit.work.id)
            dropPrivateCopy(owner: edit.owner, id: edit.work.id)
        }
    }

    /// 编辑器提交成功（或明确删除）后，把本地星标 / 待同步状态同步到目标状态；快照由 record 更新。
    private func applyLocalBookmark(edit: BookmarkEdit, target: BookmarkSelection?) {
        guard edit.owner == currentOwner else { return }
        let id = edit.work.id
        if target != nil {
            saveDevice([edit.work] + device.filter { $0.id != id })
            refreshMetadataIfNeeded(edit.work)
        } else {
            saveDevice(device.filter { $0.id != id })
        }
        pendingLocalUpload.remove(id)
        persistPending()
    }

    private func saveCopy(owner: Int64, illust: Illust) {
        guard owner > 0, illust.id > 0 else { return }
        var updated = copies
        var list = updated[owner] ?? []
        list.removeAll { $0.id == illust.id }
        list.insert(illust, at: 0)
        updated[owner] = list
        persistCopies(updated)
        copies = updated
    }

    private func savePrivateCopy(owner: Int64, illust: Illust) {
        guard owner > 0, illust.id > 0 else { return }
        var updated = privateCopies
        var list = updated[owner] ?? []
        list.removeAll { $0.id == illust.id }
        list.insert(illust, at: 0)
        updated[owner] = list
        persistPrivateCopies(updated)
        privateCopies = updated
    }

    /// Pixivision 等入口只有精简 Illust（没有尺寸/标签/分级）；收藏后异步补全，保证内容过滤和本地列表正确。
    private func refreshMetadataIfNeeded(_ illust: Illust) {
        guard illust.width <= 0 || illust.height <= 0 else { return }
        let id = illust.id
        guard id > 0 else { return }
        Task { @MainActor [weak self] in
            guard let full = await PixivRepository.shared.illustDetail(id: id) else { return }
            self?.update(full)
        }
    }

    /// 用接口返回的完整作品信息替换本地已收藏项（device / 公开 / 私密快照）。
    func update(_ illust: Illust) {
        guard illust.id > 0 else { return }
        if device.contains(where: { $0.id == illust.id }) {
            saveDevice(device.map { $0.id == illust.id ? illust : $0 })
        }
        let owner = currentOwner
        if owner > 0, let list = copies[owner], list.contains(where: { $0.id == illust.id }) {
            var updated = copies
            updated[owner] = list.map { $0.id == illust.id ? illust : $0 }
            persistCopies(updated)
            copies = updated
        }
        if owner > 0, let list = privateCopies[owner], list.contains(where: { $0.id == illust.id }) {
            var updated = privateCopies
            updated[owner] = list.map { $0.id == illust.id ? illust : $0 }
            persistPrivateCopies(updated)
            privateCopies = updated
        }
    }

    // MARK: - 下拉同步公开收藏

    /// 仅下拉公开收藏。分页失败、切号、并行编辑或取消时都不发布部分结果。返回本次读取到的去重作品数。
    func syncPublic() async -> Result<Int, Error> {
        guard !syncInProgress else { return .failure(PixivError.message(L10n.favoriteSyncingBookmarks)) }
        syncInProgress = true
        defer { syncInProgress = false }
        let owner = currentOwner
        guard owner > 0 else { return .failure(PixivError.message(L10n.commonSignInToPixivFirst)) }
        guard editor == nil else { return .failure(PixivError.message(L10n.favoriteCloseBookmarkEditingFirst)) }
        guard pendingTasks.isEmpty else { return .failure(PixivError.message(L10n.favoriteABookmarkSyncIsIn)) }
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
                    throw PixivError.message(L10n.favoriteDuplicateBookmarkPaginationCursor)
                }
                cursor = next
            }
            try Task.checkCancellation()
            guard owner == currentOwner, version == revision, editor == nil, before == copies else {
                return .failure(PixivError.message(L10n.favoriteBookmarkStatusChangedTryAgain))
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
            addCloudKnown(owner: owner, ids: works.map(\.id))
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

    /// 仅下拉私密收藏（全量分页）。失败/切号/并行编辑/取消时不发布部分结果。
    func syncPrivate() async -> Result<Int, Error> {
        guard !syncInProgress else { return .failure(PixivError.message(L10n.favoriteSyncingBookmarks)) }
        syncInProgress = true
        defer { syncInProgress = false }
        let owner = currentOwner
        guard owner > 0 else { return .failure(PixivError.message(L10n.commonSignInToPixivFirst)) }
        guard editor == nil else { return .failure(PixivError.message(L10n.favoriteCloseBookmarkEditingFirst)) }
        guard pendingTasks.isEmpty else { return .failure(PixivError.message(L10n.favoriteABookmarkSyncIsIn)) }
        let version = revision
        let before = privateCopies
        let query = BookmarkQuery(owner: owner, visibility: .private)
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
                    throw PixivError.message(L10n.favoriteDuplicateBookmarkPaginationCursor)
                }
                cursor = next
            }
            try Task.checkCancellation()
            guard owner == currentOwner, version == revision, editor == nil, before == privateCopies else {
                return .failure(PixivError.message(L10n.favoriteBookmarkStatusChangedTryAgain))
            }
            let works = order.compactMap { unique[$0] }
            var updated = privateCopies
            if works.isEmpty {
                updated.removeValue(forKey: owner)
            } else {
                updated[owner] = works
            }
            persistPrivateCopies(updated)
            privateCopies = updated
            addCloudKnown(owner: owner, ids: works.map(\.id))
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

    // MARK: - 下拉同步公开 / 私密收藏

    private func load() {
        let result = snapshotStore.loadOrMigrate(
            legacyDevice: defaults.data(forKey: PrefsKeys.favoritesItems),
            legacyCopies: defaults.data(forKey: PrefsKeys.bookmarkCopies),
            legacyPrivateCopies: defaults.data(forKey: PrefsKeys.privateBookmarkCopies),
            legacyPending: defaults.data(forKey: PrefsKeys.favoritesPendingUpload)
        )
        for error in result.errors {
            AppLog.storage.error("favorites snapshot load: \(error, privacy: .public)")
        }
        if !result.errors.isEmpty {
            persistenceError = L10n.favoriteSomeFavoritesDataCouldNot
        }
        device = result.device
        copies = result.copies
        privateCopies = result.privateCopies
        unconfirmed = Set(defaults.stringArray(forKey: PrefsKeys.bookmarkUnconfirmed) ?? [])
        if let pending = result.pendingUpload {
            pendingLocalUpload = pending
        } else {
            // 旧版本没有待同步记录：把当前本地星标视为待补存，登录后按云端状态逐个核对。
            pendingLocalUpload = Set(device.map(\.id))
            persistPending()
        }
        if result.removeLegacyDeviceKey { defaults.removeObject(forKey: PrefsKeys.favoritesItems) }
        if result.removeLegacyCopiesKey { defaults.removeObject(forKey: PrefsKeys.bookmarkCopies) }
        if result.removeLegacyPrivateCopiesKey { defaults.removeObject(forKey: PrefsKeys.privateBookmarkCopies) }
        if result.removeLegacyPendingKey { defaults.removeObject(forKey: PrefsKeys.favoritesPendingUpload) }
    }

    private func saveDevice(_ value: [Illust]) {
        device = value
        do {
            let data = try FavoritesSnapshotStore.encodeDevice(value)
            writeSnapshot(data, to: .device)
        } catch {
            reportPersistenceFailure(error, fileName: FavoritesSnapshotStore.FileName.device.rawValue)
        }
    }

    private func persistPending() {
        do {
            let data = try FavoritesSnapshotStore.encodePending(pendingLocalUpload)
            writeSnapshot(data, to: .pendingUpload)
        } catch {
            reportPersistenceFailure(error, fileName: FavoritesSnapshotStore.FileName.pendingUpload.rawValue)
        }
    }

    private func persistCopies(_ value: [Int64: [Illust]]) {
        do {
            let data = try FavoritesSnapshotStore.encodeCopies(value)
            writeSnapshot(data, to: .copies)
        } catch {
            reportPersistenceFailure(error, fileName: FavoritesSnapshotStore.FileName.copies.rawValue)
        }
    }

    private func persistPrivateCopies(_ value: [Int64: [Illust]]) {
        do {
            let data = try FavoritesSnapshotStore.encodeCopies(value)
            writeSnapshot(data, to: .privateCopies)
        } catch {
            reportPersistenceFailure(error, fileName: FavoritesSnapshotStore.FileName.privateCopies.rawValue)
        }
    }

    /// 串行后台队列写入，保证连续快速操作下最终落盘内容仍是最新快照。
    private func writeSnapshot(_ data: Data, to name: FavoritesSnapshotStore.FileName) {
        let store = snapshotStore
        snapshotQueue.async { [weak self] in
            do {
                try store.write(data, to: name)
                Task { @MainActor [weak self] in
                    if self?.persistenceError != nil {
                        self?.persistenceError = nil
                    }
                }
            } catch {
                AppLog.storage.error("favorites snapshot write failed file=\(name.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
                Task { @MainActor [weak self] in
                    self?.persistenceError = L10n.favoriteFailedToSaveFavoritesData
                }
            }
        }
    }

    private func reportPersistenceFailure(_ error: Error, fileName: String) {
        AppLog.storage.error("favorites snapshot encode failed file=\(fileName, privacy: .public): \(error.localizedDescription, privacy: .public)")
        persistenceError = L10n.favoriteFailedToSaveFavoritesData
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

    private func dropPrivateCopy(owner: Int64, id: Int64) {
        guard let list = privateCopies[owner], list.contains(where: { $0.id == id }) else { return }
        var updated = privateCopies
        updated[owner] = list.filter { $0.id != id }
        persistPrivateCopies(updated)
        privateCopies = updated
    }

    private func addCloudKnown(owner: Int64, id: Int64) {
        guard owner > 0, id > 0 else { return }
        var set = cloudKnown[owner] ?? []
        guard set.insert(id).inserted else { return }
        cloudKnown[owner] = set
    }

    private func addCloudKnown(owner: Int64, ids: [Int64]) {
        guard owner > 0, !ids.isEmpty else { return }
        var set = cloudKnown[owner] ?? []
        let before = set.count
        set.formUnion(ids.filter { $0 > 0 })
        if set.count != before { cloudKnown[owner] = set }
    }

    private func removeCloudKnown(owner: Int64, id: Int64) {
        guard owner > 0, var set = cloudKnown[owner], set.remove(id) != nil else { return }
        cloudKnown[owner] = set.isEmpty ? nil : set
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

    // MARK: - 批量收藏 / 取消

    /// 批量收藏：本地星标一次合并写盘，登录后按队列串行同步 pixiv 私密收藏（不并发打爆接口）。
    func batchFavorite(_ illusts: [Illust]) async -> MultiSelectOutcome {
        guard editor == nil else {
            return MultiSelectOutcome(success: 0, skipped: 0, failed: illusts.count)
        }
        let owner = currentOwner
        resetAccount(owner)
        let epoch = accountEpoch
        var seen = Set<Int64>()
        var skipped = 0
        var targets: [Illust] = []
        for item in illusts {
            guard item.id > 0, seen.insert(item.id).inserted else {
                skipped += 1
                continue
            }
            if contains(item.id) || syncing(item.id) {
                skipped += 1
                continue
            }
            targets.append(item)
        }
        guard !targets.isEmpty else {
            return MultiSelectOutcome(success: 0, skipped: skipped, failed: 0)
        }
        let ids = Set(targets.map(\.id))
        saveDevice(targets + device.filter { !ids.contains($0.id) })
        revision += 1
        if owner <= 0 {
            pendingLocalUpload.formUnion(ids)
            persistPending()
            return MultiSelectOutcome(success: targets.count, skipped: skipped, failed: 0)
        }

        pendingIDs.formUnion(ids)
        let allKeys = Set(targets.map { "\(owner)/\($0.id)" })
        rememberUnconfirmed(unconfirmed.union(allKeys))
        var successIDs = Set<Int64>()
        var successKeys = Set<String>()
        var failed = 0
        targetsLoop: for (offset, item) in targets.enumerated() {
            guard !Task.isCancelled, owner == currentOwner, accountEpoch == epoch else {
                failed += targets.count - offset
                break
            }
            do {
                let detail = try await self.fetchBookmarkDetail(account: owner, id: item.id)
                guard !Task.isCancelled, owner == currentOwner, accountEpoch == epoch else {
                    failed += targets.count - offset
                    break targetsLoop
                }
                if detail.saved == nil {
                    try await self.applyBookmarkChange(
                        account: owner,
                        id: item.id,
                        original: nil,
                        target: BookmarkSelection(visibility: .private, tags: [])
                    )
                }
            } catch is CancellationError {
                failed += targets.count - offset
                break
            } catch {
                failed += 1
                pendingIDs.remove(item.id)
                continue
            }
            guard !Task.isCancelled, owner == currentOwner, accountEpoch == epoch else {
                failed += targets.count - offset
                break
            }
            successIDs.insert(item.id)
            successKeys.insert("\(owner)/\(item.id)")
            addCloudKnown(owner: owner, id: item.id)
            pendingIDs.remove(item.id)
            if offset < targets.count - 1 {
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
        }
        if owner == currentOwner, accountEpoch == epoch {
            pendingIDs.subtract(ids)
            rememberUnconfirmed(unconfirmed.subtracting(successKeys))
            if !successIDs.isEmpty {
                pendingLocalUpload.subtract(successIDs)
                persistPending()
                accountRevision += 1
                revision += 1
            }
        }
        return MultiSelectOutcome(success: successIDs.count, skipped: skipped, failed: failed)
    }

    /// 批量取消收藏：登录后按队列串行删除云端收藏，成功项合并一次移除本地记录。
    func batchUnfavorite(_ illusts: [Illust]) async -> MultiSelectOutcome {
        guard editor == nil else {
            return MultiSelectOutcome(success: 0, skipped: 0, failed: illusts.count)
        }
        let owner = currentOwner
        resetAccount(owner)
        let epoch = accountEpoch
        var seen = Set<Int64>()
        var skipped = 0
        var targets: [Illust] = []
        for item in illusts {
            guard item.id > 0, seen.insert(item.id).inserted else {
                skipped += 1
                continue
            }
            if !contains(item.id) || syncing(item.id) {
                skipped += 1
                continue
            }
            targets.append(item)
        }
        guard !targets.isEmpty else {
            return MultiSelectOutcome(success: 0, skipped: skipped, failed: 0)
        }
        if owner <= 0 {
            removeLocals(owner: 0, ids: Set(targets.map(\.id)))
            return MultiSelectOutcome(success: targets.count, skipped: skipped, failed: 0)
        }

        let ids = Set(targets.map(\.id))
        pendingIDs.formUnion(ids)
        var successIDs = Set<Int64>()
        var failed = 0
        targetsLoop: for (offset, item) in targets.enumerated() {
            guard !Task.isCancelled, owner == currentOwner, accountEpoch == epoch else {
                failed += targets.count - offset
                break
            }
            do {
                let detail = try await self.fetchBookmarkDetail(account: owner, id: item.id)
                guard !Task.isCancelled, owner == currentOwner, accountEpoch == epoch else {
                    failed += targets.count - offset
                    break targetsLoop
                }
                if let saved = detail.saved {
                    try await self.applyBookmarkChange(
                        account: owner,
                        id: item.id,
                        original: saved,
                        target: nil
                    )
                }
            } catch is CancellationError {
                failed += targets.count - offset
                break
            } catch {
                failed += 1
                pendingIDs.remove(item.id)
                continue
            }
            guard !Task.isCancelled, owner == currentOwner, accountEpoch == epoch else {
                failed += targets.count - offset
                break
            }
            successIDs.insert(item.id)
            pendingIDs.remove(item.id)
            if offset < targets.count - 1 {
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
        }
        if owner == currentOwner, accountEpoch == epoch {
            pendingIDs.subtract(ids)
            if !successIDs.isEmpty {
                removeLocals(owner: owner, ids: successIDs)
                accountRevision += 1
            }
        }
        return MultiSelectOutcome(success: successIDs.count, skipped: skipped, failed: failed)
    }

    /// 合并一次移除本地星标 / 收藏快照 / 云已知 / 待同步标记，并只写盘一次。
    private func removeLocals(owner: Int64, ids: Set<Int64>) {
        guard owner == currentOwner, !ids.isEmpty else { return }
        let nextUnconfirmed = Set(unconfirmed.filter { key in
            guard let suffix = key.split(separator: "/").last, let id = Int64(suffix) else { return true }
            return !ids.contains(id)
        })
        rememberUnconfirmed(nextUnconfirmed)
        pendingLocalUpload.subtract(ids)
        persistPending()
        if let list = copies[owner], list.contains(where: { ids.contains($0.id) }) {
            var updated = copies
            updated[owner] = list.filter { !ids.contains($0.id) }
            persistCopies(updated)
            copies = updated
        }
        if let list = privateCopies[owner], list.contains(where: { ids.contains($0.id) }) {
            var updated = privateCopies
            updated[owner] = list.filter { !ids.contains($0.id) }
            persistPrivateCopies(updated)
            privateCopies = updated
        }
        if owner > 0, var known = cloudKnown[owner] {
            known.subtract(ids)
            cloudKnown[owner] = known.isEmpty ? nil : known
        }
        if device.contains(where: { ids.contains($0.id) }) {
            saveDevice(device.filter { !ids.contains($0.id) })
        }
        revision += 1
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
            FavoritesStore.shared.noteCloudBookmarks(owner: owner, ids: page.items.map(\.id))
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
