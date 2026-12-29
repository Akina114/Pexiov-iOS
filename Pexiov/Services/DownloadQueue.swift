import Foundation
import PexiovCore

/// 应用内原图下载队列（对应原版 `data/DownloadQueue.kt`）：
/// 单消费者串行下载，完成后写入 Documents/NexioPixiv（按类型分目录），记录落盘可重启续跑。
@MainActor
final class DownloadQueue: ObservableObject {
    static let shared = DownloadQueue()

    @Published private(set) var state = DownloadState()
    @Published private(set) var progress: DownloadProgress?
    @Published private(set) var activeKey: String?
    @Published private(set) var errorMessage: String?

    private let session = AppHTTP.imageSession
    private var activeTask: Task<Void, Never>?
    private let storeURL: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("original-downloads.json")
    }()

    private init() {
        if FileManager.default.fileExists(atPath: storeURL.path) {
            if let text = try? String(contentsOf: storeURL, encoding: .utf8),
               let loaded = try? DownloadStoreCodec.decode(text) {
                state = loaded
            } else {
                errorMessage = L10n.downloadCouldnTReadDownloadHistory
            }
        }
        startNextIfNeeded()
    }

    var waitingCount: Int { state.pages.filter(\.waiting).count }
    var savedCount: Int { state.pages.filter(\.saved).count }
    var failedCount: Int { state.pages.filter { $0.failure != nil }.count }

    /// 返回实际新增的页数，已在队列内的页（含已完成、失败）不重复加入。
    @discardableResult
    func enqueue(illust: Illust, indices: [Int]) -> Int {
        let settings = SettingsStore.shared
        let urls = illust.pageUrls
        let dir = SaveFileName.imageSubDir(type: illust.type, byType: settings.saveByType)
        let renamed = settings.renameOnSave
        let requests: [DownloadPage] = indices.compactMap { index in
            guard urls.indices.contains(index) else { return nil }
            let base = SaveFileName.base(
                title: illust.title,
                userName: illust.userName,
                id: illust.id,
                page: index,
                renamed: renamed
            )
            return DownloadPage(
                id: illust.id,
                index: index,
                title: illust.title,
                url: urls[index],
                base: base,
                dir: dir
            )
        }
        let (updated, added) = state.enqueueCount(requests)
        guard added > 0 else { return 0 }
        state = updated
        persist()
        FeatureLogRecorder.shared.record("加入下载", detail: "id=\(illust.id) pages=\(added)")
        startNextIfNeeded()
        return added
    }

    /// 移除一条下载：等待中的取消排队；正在下载的会取消当前请求；已保存的只删记录（文件保留）。
    func remove(key: String) {
        guard state.pages.contains(where: { $0.key == key }) else { return }
        let active = activeKey == key
        if active {
            activeTask?.cancel()
        }
        state = state.remove(key)
        persist()
        FeatureLogRecorder.shared.record("移除下载", detail: key)
        if !active {
            startNextIfNeeded()
        }
    }

    func setPaused(_ paused: Bool) {
        guard state.paused != paused else { return }
        var copy = state
        copy.paused = paused
        state = copy
        persist()
        if paused {
            activeTask?.cancel()
        } else {
            startNextIfNeeded()
        }
    }

    func retry(key: String? = nil) {
        let updated = state.retry(key)
        guard updated != state else { return }
        state = updated
        persist()
        startNextIfNeeded()
    }

    func clearCompleted() {
        let updated = state.clearCompleted()
        guard updated != state else { return }
        state = updated
        persist()
    }

    private func startNextIfNeeded() {
        guard activeTask == nil, !state.paused else { return }
        guard let page = state.pages.first(where: \.waiting) else {
            activeKey = nil
            progress = nil
            return
        }
        activeKey = page.key
        progress = DownloadProgress(key: page.key)
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.run(page)
        }
        activeTask = task
    }

    private func run(_ page: DownloadPage) async {
        if Task.isCancelled {
            activeTask = nil
            activeKey = nil
            progress = nil
            startNextIfNeeded()
            return
        }
        let result = await download(page)
        let cancelled = Task.isCancelled
        activeTask = nil
        activeKey = nil
        progress = nil
        if cancelled || state.paused {
            // 暂停/中断：保留等待状态，恢复后重新下载这一页。
            startNextIfNeeded()
            return
        }
        switch result {
        case .success:
            var saved = page
            saved.saved = true
            saved.failure = nil
            saved.pendingUri = nil
            state = state.replace(saved)
        case .failure(let error):
            if error is CancellationError {
                startNextIfNeeded()
                return
            }
            var failed = page
            failed.failureReason = Self.failureReason(error)
            state = state.replace(failed)
        }
        persist()
        notifySummaryIfIdle()
        startNextIfNeeded()
    }

    private func notifySummaryIfIdle() {
        guard NotifySettingsStore.shared.downloadNotify else { return }
        guard !state.paused, !state.pages.isEmpty else { return }
        guard state.pages.allSatisfy({ !$0.waiting }) else { return }
        let saved = savedCount
        let failed = failedCount
        let title: String
        let body: String
        if failed == 0 {
            title = L10n.downloadDownloadComplete
            body = L10n.downloadSavedPagesToNexiopixiv(saved)
        } else if saved == 0 {
            title = L10n.downloadDownloadFailed
            let reason = state.pages.first(where: { $0.failure != nil })?.localizedFailure ?? L10n.downloadPleaseTryAgain
            body = L10n.downloadPagesFailed(failed, reason)
        } else {
            title = L10n.downloadDownloadPartiallyCompleted
            body = L10n.downloadSavedPagesFailed(saved, String(failed))
        }
        Task { await AppNotifier.post(id: "download-queue-summary", title: title, body: body, route: "downloads") }
    }

    private func download(_ page: DownloadPage) async -> Result<Void, Error> {
        let candidates = PixivOriginal.candidates(page.url, index: page.index)
        guard !candidates.isEmpty else {
            return .failure(DownloadFailureReason.noOriginalURL)
        }
        var lastError: Error = DownloadFailureReason.saveFailed
        for candidate in candidates {
            if Task.isCancelled { return .failure(CancellationError()) }
            guard let url = URL(string: candidate) else { continue }
            do {
                var request = URLRequest(url: url)
                request.setValue(AuthCore.userAgentsDesktop, forHTTPHeaderField: "User-Agent")
                request.setValue("https://www.pixiv.net/", forHTTPHeaderField: "Referer")
                let (tempURL, response) = try await session.download(for: request)
                do {
                    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard (200..<300).contains(code) else { throw PixivError.http(code) }
                    let size = (try? tempURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    guard size > 0 else { throw DownloadFailureReason.emptyResponse }
                    try Task.checkCancellation()
                    let ext = PixivOriginal.guessedExtension(candidate)
                    let fileURL = try destinationURL(for: page, ext: ext)
                    try Self.moveDownloadedFile(from: tempURL, to: fileURL)
                    return .success(())
                } catch {
                    try? FileManager.default.removeItem(at: tempURL)
                    throw error
                }
            } catch is CancellationError {
                return .failure(CancellationError())
            } catch {
                lastError = error
                AppLog.download.error("download candidate failed host=\(url.host() ?? "", privacy: .public) error=\(String(describing: error), privacy: .public)")
                continue
            }
        }
        return .failure(lastError)
    }

    /// 把 URLSession 临时文件原子替换到目标路径（跨卷时回退为复制后删除）。
    private static func moveDownloadedFile(from source: URL, to destination: URL) throws {
        let fm = FileManager.default
        let parent = destination.deletingLastPathComponent()
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".\(UUID().uuidString).part")
        defer { try? fm.removeItem(at: staging) }
        do {
            try fm.moveItem(at: source, to: staging)
        } catch {
            try fm.copyItem(at: source, to: staging)
            try? fm.removeItem(at: source)
        }
        if fm.fileExists(atPath: destination.path) {
            _ = try fm.replaceItemAt(destination, withItemAt: staging)
        } else {
            try fm.moveItem(at: staging, to: destination)
        }
    }

    private func destinationURL(for page: DownloadPage, ext: String) throws -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var dir = docs.appendingPathComponent("NexioPixiv", isDirectory: true)
        if !page.dir.isEmpty {
            dir = dir.appendingPathComponent(page.dir, isDirectory: true)
        }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let cleanExt = ext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "jpg" : ext
        return dir.appendingPathComponent("\(page.base).\(cleanExt)")
    }

    private func persist() {
        let text = DownloadStoreCodec.encode(state)
        do {
            let dir = storeURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try text.write(to: storeURL, atomically: true, encoding: .utf8)
            errorMessage = nil
        } catch {
            AppLog.download.error("download store write failed: \(error.localizedDescription, privacy: .public)")
            errorMessage = L10n.downloadCouldnTSaveDownloadHistory
        }
    }

    static func failureReason(_ error: Error) -> DownloadFailureReason {
        if let reason = error as? DownloadFailureReason {
            return reason
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotFindHost, .dnsLookupFailed, .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return .cannotConnectImageServer
            case .timedOut:
                return .timedOut
            default:
                return .transferInterrupted
            }
        }
        if let pixiv = error as? PixivError {
            switch pixiv {
            case .http(let code): return .http(code)
            case .message(let text): return .custom(String(text.prefix(100)))
            }
        }
        return .saveFailed
    }

    static func failureLabel(_ error: Error) -> String {
        failureReason(error).localizedMessage
    }
}
