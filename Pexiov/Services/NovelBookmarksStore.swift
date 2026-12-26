import Foundation
import PexiovCore

/// 阅读器书签：本地原子 JSON 持久化；单本上限 80 条、全局上限 500 条，摘录最多 48 字。
struct NovelBookmark: Codable, Hashable, Identifiable {
    let id: String
    let novelId: Int64
    let blockIndex: Int
    let paragraphIndex: Int
    let chapterTitle: String
    let excerpt: String
    let createdAt: Double
}

@MainActor
final class NovelBookmarksStore: ObservableObject {
    static let shared = NovelBookmarksStore()

    @Published private(set) var items: [NovelBookmark] = []

    private let fm = FileManager.default
    private let directoryURL: URL
    private let fileURL: URL
    private let perNovelLimit = 80
    private let globalLimit = 500
    private let excerptLimit = 48
    private let chapterLimit = 80

    private init() {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        directoryURL = base.appendingPathComponent("PexiovNovelBookmarks", isDirectory: true)
        fileURL = directoryURL.appendingPathComponent("bookmarks.json")
        try? fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        load()
        migrateLegacyIfNeeded()
    }

    func list(for novelId: Int64) -> [NovelBookmark] {
        items
            .filter { $0.novelId == novelId }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func add(
        novelId: Int64,
        blockIndex: Int,
        paragraphIndex: Int,
        chapterTitle: String,
        excerpt: String
    ) {
        let trimmedChapter = String(chapterTitle.trimmingCharacters(in: .whitespacesAndNewlines).prefix(chapterLimit))
        let trimmedExcerpt = String(excerpt.trimmingCharacters(in: .whitespacesAndNewlines).prefix(excerptLimit))
        var next = items.filter { $0.novelId != novelId || $0.blockIndex != blockIndex }
        let bookmark = NovelBookmark(
            id: UUID().uuidString,
            novelId: novelId,
            blockIndex: blockIndex,
            paragraphIndex: paragraphIndex,
            chapterTitle: trimmedChapter,
            excerpt: trimmedExcerpt,
            createdAt: Date().timeIntervalSince1970
        )
        next.append(bookmark)
        let novelItems = next
            .filter { $0.novelId == novelId }
            .sorted { $0.createdAt > $1.createdAt }
        if novelItems.count > perNovelLimit {
            let overflow = Set(novelItems.dropFirst(perNovelLimit).map(\.id))
            next.removeAll { overflow.contains($0.id) }
        }
        if next.count > globalLimit {
            let sorted = next.sorted { $0.createdAt > $1.createdAt }
            next = Array(sorted.prefix(globalLimit))
        }
        items = next
        save()
    }

    func remove(id: String) {
        let before = items.count
        items.removeAll { $0.id == id }
        if items.count != before { save() }
    }

    private func load() {
        guard fm.fileExists(atPath: fileURL.path) else {
            items = []
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode([NovelBookmark].self, from: data)
            items = sanitize(decoded)
        } catch {
            AppLog.storage.error("novel bookmarks decode failed: \(error.localizedDescription, privacy: .public)")
            let stamp = Int(Date().timeIntervalSince1970)
            let backup = directoryURL.appendingPathComponent("bookmarks.corrupt-\(stamp).json")
            try? fm.copyItem(at: fileURL, to: backup)
            items = []
        }
    }

    private func migrateLegacyIfNeeded() {
        guard !fm.fileExists(atPath: fileURL.path) else { return }
        guard let data = UserDefaults.standard.data(forKey: PrefsKeys.novelBookmarks) else { return }
        do {
            let decoded = try JSONDecoder().decode([NovelBookmark].self, from: data)
            items = sanitize(decoded)
            save()
            UserDefaults.standard.removeObject(forKey: PrefsKeys.novelBookmarks)
        } catch {
            AppLog.storage.error("legacy novel bookmarks decode failed: \(error.localizedDescription, privacy: .public)")
            let stamp = Int(Date().timeIntervalSince1970)
            let backup = directoryURL.appendingPathComponent("legacy-corrupt-\(stamp).json")
            try? data.write(to: backup, options: .atomic)
            UserDefaults.standard.removeObject(forKey: PrefsKeys.novelBookmarks)
            items = []
        }
    }

    private func sanitize(_ list: [NovelBookmark]) -> [NovelBookmark] {
        let trimmed = list.map { bookmark in
            NovelBookmark(
                id: bookmark.id,
                novelId: bookmark.novelId,
                blockIndex: bookmark.blockIndex,
                paragraphIndex: bookmark.paragraphIndex,
                chapterTitle: String(bookmark.chapterTitle.prefix(chapterLimit)),
                excerpt: String(bookmark.excerpt.prefix(excerptLimit)),
                createdAt: bookmark.createdAt
            )
        }
        return Array(trimmed.sorted { $0.createdAt > $1.createdAt }.prefix(globalLimit))
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            AppLog.storage.error("novel bookmarks write failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
