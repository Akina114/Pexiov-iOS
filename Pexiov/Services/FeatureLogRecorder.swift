import Combine
import Foundation

struct FeatureLogFile: Identifiable, Equatable {
    let url: URL
    let name: String
    let size: Int64
    let modified: Date

    var id: String { url.path }
}

/// 后台串行文件存储：复用 FileHandle、限制单文件大小并轮转保留最近文件。
actor FeatureLogStorage {
    private let fm = FileManager.default
    private let directoryURL: URL
    private let markerURL: URL
    private let maxFileBytes: Int64 = 2_000_000
    private let maxFiles = 30
    private var handle: FileHandle?
    private var activeURL: URL?
    private var activeBytes: Int64 = 0

    init(directoryURL: URL, markerURL: URL) {
        self.directoryURL = directoryURL
        self.markerURL = markerURL
        try? fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    deinit {
        try? handle?.close()
    }

    func startSession(name: String, header: String) throws -> URL {
        try? handle?.close()
        handle = nil
        let data = Data(header.utf8)
        let url = directoryURL.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        try name.write(to: markerURL, atomically: true, encoding: .utf8)
        let nextHandle = try FileHandle(forWritingTo: url)
        try nextHandle.seekToEnd()
        handle = nextHandle
        activeURL = url
        activeBytes = Int64(data.count)
        cleanupOldFiles()
        return url
    }

    func adoptFile(name: String) throws {
        try? handle?.close()
        handle = nil
        let url = directoryURL.appendingPathComponent(name)
        guard fm.fileExists(atPath: url.path) else { return }
        let attrs = try? fm.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let nextHandle = try FileHandle(forWritingTo: url)
        try nextHandle.seekToEnd()
        handle = nextHandle
        activeURL = url
        activeBytes = size
        cleanupOldFiles()
    }

    /// 追加一条日志；单文件超过上限时轮转新文件并返回新 URL。
    func append(_ text: String) throws -> URL? {
        guard let activeURL, let handle else { return nil }
        let data = Data(text.utf8)
        if activeBytes > 0, activeBytes + Int64(data.count) > maxFileBytes {
            try? handle.close()
            self.handle = nil
            let base = activeURL.deletingPathExtension().lastPathComponent
            var index = 1
            var next = directoryURL.appendingPathComponent("\(base)-\(index).log")
            while fm.fileExists(atPath: next.path) {
                index += 1
                next = directoryURL.appendingPathComponent("\(base)-\(index).log")
            }
            try data.write(to: next, options: .atomic)
            try next.lastPathComponent.write(to: markerURL, atomically: true, encoding: .utf8)
            let nextHandle = try FileHandle(forWritingTo: next)
            try nextHandle.seekToEnd()
            self.handle = nextHandle
            self.activeURL = next
            activeBytes = Int64(data.count)
            cleanupOldFiles()
            return next
        }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
        activeBytes += Int64(data.count)
        return nil
    }

    func stopSession() {
        try? handle?.close()
        handle = nil
        activeURL = nil
        activeBytes = 0
        try? fm.removeItem(at: markerURL)
    }

    func clearAll() {
        try? handle?.close()
        handle = nil
        activeURL = nil
        activeBytes = 0
        try? fm.removeItem(at: markerURL)
        let urls = (try? fm.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil)) ?? []
        for url in urls where url.pathExtension.lowercased() == "log" {
            try? fm.removeItem(at: url)
        }
        try? fm.removeItem(at: fm.temporaryDirectory.appendingPathComponent("Pexiov-feature-logs.txt"))
    }

    func combinedLogURL() -> URL? {
        let urls = sortedLogFiles()
        guard !urls.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var text = "Pexiov 功能日志\n导出时间：\(formatter.string(from: Date()))\n\n"
        for url in urls {
            text += "===== \(url.lastPathComponent) =====\n"
            text += (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            text += "\n"
        }
        let target = fm.temporaryDirectory.appendingPathComponent("Pexiov-feature-logs.txt")
        do {
            try text.write(to: target, atomically: true, encoding: .utf8)
            return target
        } catch {
            return nil
        }
    }

    private func sortedLogFiles() -> [URL] {
        let urls = (try? fm.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []
        return urls.filter { $0.pathExtension.lowercased() == "log" }.sorted { lhs, rhs in
            let l = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let r = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return l > r
        }
    }

    private func cleanupOldFiles() {
        let sorted = sortedLogFiles()
        guard sorted.count > maxFiles else { return }
        var keep = Set(sorted.prefix(maxFiles))
        if let activeURL { keep.insert(activeURL) }
        for url in sorted where !keep.contains(url) {
            try? fm.removeItem(at: url)
        }
    }
}

/// 本地功能日志录制（移植自上游思路）：只写在本机 Application Support/PexiovFeatureLog，
/// 不记录令牌、Cookie、API Key、邮箱正文；用户手动开始/停止，崩溃或被系统杀死后下次启动自动恢复。
/// 写盘串行交给后台 actor，主线程只维护预览与 UI 状态。
@MainActor
final class FeatureLogRecorder: ObservableObject {
    static let shared = FeatureLogRecorder()

    @Published private(set) var recording = false
    @Published private(set) var entries: [String] = []
    @Published private(set) var files: [FeatureLogFile] = []

    private let fm = FileManager.default
    private let directoryURL: URL
    private let activeMarkerURL: URL
    private let storage: FeatureLogStorage
    private var activeURL: URL?
    private var ioChain: Task<Void, Never>?
    private let maxPreviewEntries = 500

    private init() {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        directoryURL = base.appendingPathComponent("PexiovFeatureLog", isDirectory: true)
        activeMarkerURL = directoryURL.appendingPathComponent("active_session.txt")
        storage = FeatureLogStorage(directoryURL: directoryURL, markerURL: activeMarkerURL)
        recoverIfNeeded()
        refreshFiles()
    }

    var currentURL: URL? {
        if let activeURL { return activeURL }
        return files.first?.url
    }

    func start() {
        guard !recording else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "session-\(formatter.string(from: Date())).log"
        let url = directoryURL.appendingPathComponent(name)
        let header = "[\(timestamp())] 开始录制\n"
        recording = true
        activeURL = url
        entries = [header.trimmingCharacters(in: .newlines)]
        enqueueIO { storage in
            do {
                let started = try await storage.startSession(name: name, header: header)
                self.activeURL = started
                self.refreshFiles()
            } catch {
                AppLog.storage.error("feature log start failed: \(error.localizedDescription, privacy: .public)")
                self.recording = false
                self.activeURL = nil
                self.entries = []
                self.refreshFiles()
            }
        }
        record("记录开始", detail: name)
    }

    func stop() {
        guard recording else { return }
        record("记录停止")
        recording = false
        activeURL = nil
        enqueueIO { storage in
            await storage.stopSession()
            self.refreshFiles()
        }
    }

    func toggle() {
        if recording { stop() } else { start() }
    }

    /// 记录一条操作轨迹。调用方只传动作名与必要 ID，不要传令牌、Cookie、搜索词或正文。
    func record(_ action: String, detail: String = "") {
        guard recording, activeURL != nil else { return }
        let text = detail.isEmpty ? action : "\(action) · \(detail)"
        let line = "[\(timestamp())] \(text)"
        entries.append(line)
        if entries.count > maxPreviewEntries {
            entries.removeFirst(entries.count - maxPreviewEntries)
        }
        enqueueIO { storage in
            do {
                if let rotated = try await storage.append(line + "\n"), self.recording {
                    self.activeURL = rotated
                    self.refreshFiles()
                }
            } catch {
                AppLog.storage.error("feature log write failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// 在后台 actor 汇总全部日志并写临时文件。
    func combinedLogURL() async -> URL? {
        let pending = ioChain
        await pending?.value
        return await storage.combinedLogURL()
    }

    func clearAll() {
        if recording {
            recording = false
            activeURL = nil
        }
        entries = []
        enqueueIO { storage in
            await storage.clearAll()
            self.refreshFiles()
        }
    }

    func refreshFiles() {
        let urls = (try? fm.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
        )) ?? []
        files = urls.filter { $0.pathExtension.lowercased() == "log" }.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else {
                return nil
            }
            return FeatureLogFile(
                url: url,
                name: url.lastPathComponent,
                size: Int64(values.fileSize ?? 0),
                modified: values.contentModificationDate ?? .distantPast
            )
        }.sorted { $0.modified > $1.modified }
    }

    private static func isSafeLogName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 120,
              name != ".", name != "..",
              !name.contains("/"), !name.contains("\\"),
              name.hasPrefix("session-"), name.hasSuffix(".log") else {
            return false
        }
        return true
    }

    private func recoverIfNeeded() {
        guard let raw = try? String(contentsOf: activeMarkerURL, encoding: .utf8) else { return }
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isSafeLogName(name) else {
            try? fm.removeItem(at: activeMarkerURL)
            return
        }
        let url = directoryURL.appendingPathComponent(name).standardizedFileURL
        guard url.deletingLastPathComponent() == directoryURL.standardizedFileURL,
              fm.fileExists(atPath: url.path) else {
            try? fm.removeItem(at: activeMarkerURL)
            return
        }
        activeURL = url
        recording = true
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let lines = text.split(separator: "\n").map(String.init)
        entries = Array(lines.suffix(maxPreviewEntries))
        let storageName = name
        enqueueIO { storage in
            try? await storage.adoptFile(name: storageName)
        }
        record("恢复录制", detail: "应用重启后自动恢复上次录制")
    }

    private func enqueueIO(_ operation: @escaping @MainActor (FeatureLogStorage) async -> Void) {
        let previous = ioChain
        let storage = self.storage
        ioChain = Task { @MainActor in
            await previous?.value
            await operation(storage)
        }
    }

    private func timestamp() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: Date())
    }
}
