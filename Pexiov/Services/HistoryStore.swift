import SwiftUI
import PexiovCore

/// 本机浏览历史与小说断点（对应 Android 原版 `HistoryStore.kt`）：同存同清。
@MainActor
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()

    @Published private(set) var entries: [HistoryEntry] = []
    private let defaults = UserDefaults.standard

    private init() {
        entries = HistoryRecords.decode(defaults.string(forKey: PrefsKeys.historyEntries))
    }

    private func persist(_ next: [HistoryEntry]) {
        guard next != entries else { return }
        entries = next
        if next.isEmpty {
            defaults.removeObject(forKey: PrefsKeys.historyEntries)
        } else {
            defaults.set(HistoryRecords.encode(next), forKey: PrefsKeys.historyEntries)
        }
    }

    func record(
        kind: HistoryKind,
        id: String,
        title: String,
        cover: String,
        authorId: Int64 = 0,
        tags: [String] = []
    ) {
        guard !id.isEmpty else { return }
        let entry = HistoryEntry(
            id: id,
            kind: kind,
            title: title,
            cover: cover,
            ts: Int64(Date().timeIntervalSince1970 * 1000),
            authorId: authorId,
            tags: tags
        )
        persist(HistoryRecords.opened(entries, entry: entry))
    }

    /// 打开小说：记录一次浏览并返回携带旧进度的会话快照。
    @discardableResult
    func openNovel(_ novel: Novel) -> HistoryEntry {
        let entry = HistoryEntry(
            id: String(novel.id),
            kind: .novel,
            title: novel.title,
            cover: novel.coverUrl,
            ts: Int64(Date().timeIntervalSince1970 * 1000),
            authorId: novel.userId,
            tags: novel.tags
        )
        let next = HistoryRecords.opened(entries, entry: entry)
        persist(next)
        return next.first ?? entry
    }

    func progress(forNovelId id: Int64) -> NovelProgress? {
        entries.first { $0.kind == .novel && $0.id == String(id) }?.progress
    }

    func saveNovel(session: HistoryEntry?, progress: NovelProgress?) {
        guard let session else { return }
        persist(HistoryRecords.save(entries, session: session, progress: progress))
    }

    func clear() {
        persist([])
    }
}
