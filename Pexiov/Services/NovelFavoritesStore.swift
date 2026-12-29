import Combine
import Foundation
import PexiovCore

/// 本地小说「喜欢」：按账号隔离存 Application Support 原子 JSON，登录后串行同步到 pixiv 公开小说收藏。
@MainActor
final class NovelFavoritesStore: ObservableObject {
    static let shared = NovelFavoritesStore()

    @Published private(set) var owner: Int64 = 0
    @Published private(set) var items: [Novel] = []
    @Published private(set) var syncing: Set<Int64> = []
    @Published private(set) var lastError: String?

    private let fm = FileManager.default
    private let directoryURL: URL
    private let maxItems = 300

    private var accountEpoch: UInt64 = 0
    private var syncWorkers: [Int64: Task<Void, Never>] = [:]
    private var pendingState: [Int64: Bool] = [:]
    private var pendingNovel: [Int64: Novel] = [:]
    private var syncedState: [Int64: Bool] = [:]

    private init() {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        directoryURL = base.appendingPathComponent("PexiovNovelFavorites", isDirectory: true)
        try? fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        owner = Self.currentOwner()
        load(owner: owner)
        migrateLegacyIfNeeded(owner: owner)
    }

    private static func currentOwner() -> Int64 {
        let auth = AuthManager.shared
        return auth.isLoggedIn ? auth.userId : 0
    }

    private func fileURL(owner: Int64) -> URL {
        directoryURL.appendingPathComponent("user-\(owner).json")
    }

    private func minimal(_ novel: Novel) -> Novel {
        var stored = novel
        stored.content = ""
        stored.description = ""
        stored.embeddedImages = [:]
        stored.tagTranslations = [:]
        return stored
    }

    private func load(owner: Int64) {
        let url = fileURL(owner: owner)
        guard fm.fileExists(atPath: url.path) else {
            items = []
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([Novel].self, from: data)
            items = Array(decoded.map(minimal).prefix(maxItems))
        } catch {
            AppLog.storage.error("novel favorites decode failed: \(error.localizedDescription, privacy: .public)")
            backupCorruptFile(url)
            items = []
        }
    }

    private func backupCorruptFile(_ url: URL) {
        let stamp = String(Int(Date().timeIntervalSince1970))
        let backup = url.deletingPathExtension()
            .appendingPathExtension("corrupt-\(stamp).json")
        try? fm.copyItem(at: url, to: backup)
    }

    private func migrateLegacyIfNeeded(owner: Int64) {
        let target = fileURL(owner: owner)
        guard !fm.fileExists(atPath: target.path) else { return }
        guard let raw = UserDefaults.standard.string(forKey: PrefsKeys.novelFavorites),
              let data = raw.data(using: .utf8) else { return }
        do {
            let decoded = try JSONDecoder().decode([Novel].self, from: data)
            items = Array(decoded.map(minimal).prefix(maxItems))
            persist()
            UserDefaults.standard.removeObject(forKey: PrefsKeys.novelFavorites)
        } catch {
            AppLog.storage.error("legacy novel favorites decode failed: \(error.localizedDescription, privacy: .public)")
            let backup = directoryURL.appendingPathComponent("legacy-corrupt-\(Int(Date().timeIntervalSince1970)).json")
            try? data.write(to: backup, options: .atomic)
            UserDefaults.standard.removeObject(forKey: PrefsKeys.novelFavorites)
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(items.map(minimal)) else { return }
        let url = fileURL(owner: owner)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            AppLog.storage.error("novel favorites write failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func isLiked(_ id: Int64) -> Bool {
        items.contains(where: { $0.id == id })
    }

    func clearError() {
        if lastError != nil { lastError = nil }
    }

    /// 切号 / 登出：取消在途同步，清空旧账号内存态并加载新账号文件。
    func resetAccount(_ owner: Int64? = nil) {
        let target = owner ?? Self.currentOwner()
        guard target != self.owner else { return }
        accountEpoch &+= 1
        syncWorkers.values.forEach { $0.cancel() }
        syncWorkers.removeAll()
        pendingState.removeAll()
        pendingNovel.removeAll()
        syncedState.removeAll()
        syncing.removeAll()
        lastError = nil
        self.owner = target
        load(owner: target)
    }

    private func ensureCurrentOwner() {
        let uid = Self.currentOwner()
        if uid != owner {
            resetAccount(uid)
        }
    }

    func toggle(_ novel: Novel) {
        guard novel.id > 0 else { return }
        ensureCurrentOwner()
        let id = novel.id
        let owner = Self.currentOwner()
        if let index = items.firstIndex(where: { $0.id == id }) {
            let existing = items.remove(at: index)
            persist()
            pendingNovel[id] = minimal(existing)
            pendingState[id] = false
        } else {
            let stored = minimal(novel)
            if items.count >= maxItems {
                items.removeLast(items.count - maxItems + 1)
            }
            items.insert(stored, at: 0)
            persist()
            pendingNovel[id] = stored
            pendingState[id] = true
        }
        guard owner > 0, AuthManager.shared.isLoggedIn else { return }
        syncing.insert(id)
        if syncWorkers[id] == nil {
            let epoch = accountEpoch
            let task = Task { @MainActor [weak self] in
                guard let self else { return }
                await self.runSyncWorker(id: id, owner: owner, epoch: epoch)
            }
            syncWorkers[id] = task
        }
    }

    private func runSyncWorker(id: Int64, owner: Int64, epoch: UInt64) async {
        defer {
            if accountEpoch == epoch {
                syncing.remove(id)
                syncWorkers.removeValue(forKey: id)
            }
        }
        var didDebounce = false
        while !Task.isCancelled,
              accountEpoch == epoch,
              self.owner == owner,
              AuthManager.shared.isLoggedIn,
              AuthManager.shared.userId == owner {
            guard let target = pendingState[id] else { return }
            if syncedState[id] == target {
                pendingState.removeValue(forKey: id)
                return
            }
            if !didDebounce {
                didDebounce = true
                try? await Task.sleep(for: .milliseconds(120))
            }
            guard !Task.isCancelled, accountEpoch == epoch, self.owner == owner else { return }
            guard let latest = pendingState[id] else { return }
            if syncedState[id] == latest {
                pendingState.removeValue(forKey: id)
                return
            }
            let result: Result<Void, Error>
            if latest {
                result = await PixivRepository.shared.addNovelBookmark(id: id, restrict: "public")
            } else {
                result = await PixivRepository.shared.deleteNovelBookmark(id: id)
            }
            guard !Task.isCancelled,
                  accountEpoch == epoch,
                  self.owner == owner,
                  AuthManager.shared.userId == owner else { return }
            switch result {
            case .success:
                syncedState[id] = latest
                if pendingState[id] == latest {
                    pendingState.removeValue(forKey: id)
                }
                if lastError != nil { lastError = nil }
            case .failure(let error):
                let remoteBefore = syncedState[id] ?? !latest
                rollback(id: id, toLiked: remoteBefore, novel: pendingNovel[id])
                pendingState.removeValue(forKey: id)
                let message = (error as? PixivWebError)?.message
                    ?? (error as? PixivError)?.message
                    ?? ErrorText.of(error)
                lastError = L10n.novelLikeSyncFailedLocalState(message)
                return
            }
        }
    }

    private func rollback(id: Int64, toLiked: Bool, novel: Novel?) {
        if toLiked {
            if !items.contains(where: { $0.id == id }), let novel {
                items.insert(minimal(novel), at: 0)
            }
        } else {
            items.removeAll { $0.id == id }
        }
        persist()
    }
}
