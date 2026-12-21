import Foundation

/// 小说阅读进度：用原文段落指纹定位，段内偏移按实际段高折算（对应 Android 原版 `NovelProgress.kt`）。
public struct NovelProgress: Codable, Hashable, Sendable {
    public let paragraph: Int
    public let count: Int
    public let fingerprint: Int
    public let offset: Int
    public let height: Int

    enum CodingKeys: String, CodingKey {
        case paragraph, count, offset, height
        case fingerprint = "hash"
    }

    public init?(paragraph: Int, count: Int, fingerprint: Int, offset: Int, height: Int) {
        guard count > 0, paragraph >= 0, paragraph < count, height > 0, offset >= 0, offset < height else {
            return nil
        }
        self.paragraph = paragraph
        self.count = count
        self.fingerprint = fingerprint
        self.offset = offset
        self.height = height
    }

    /// 稳定的段落指纹（不用 Swift 随机化的 hashValue，保证跨启动可读）。
    public static func fingerprint(of line: String) -> Int {
        var hash: UInt32 = 2166136261
        for byte in line.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16777619
        }
        return Int(Int32(bitPattern: hash))
    }

    public static func capture(lines: [String], index: Int, offset: Int, height: Int) -> NovelProgress? {
        guard lines.indices.contains(index), height > 0 else { return nil }
        return NovelProgress(
            paragraph: index,
            count: lines.count,
            fingerprint: fingerprint(of: lines[index]),
            offset: min(max(offset, 0), height - 1),
            height: height
        )
    }

    /// 找到原段落的当前下标；若因修订被删除，回到最接近的有效段首。
    public func resolve(lines: [String]) -> Int? {
        guard !lines.isEmpty else { return nil }
        if lines.indices.contains(paragraph), Self.fingerprint(of: lines[paragraph]) == fingerprint {
            return paragraph
        }
        let matches = lines.indices.filter { Self.fingerprint(of: lines[$0]) == fingerprint }
        if let nearest = matches.min(by: { abs($0 - paragraph) < abs($1 - paragraph) }) {
            return nearest
        }
        return min(max(paragraph, 0), lines.count - 1)
    }

    /// 段内偏移按新旧段高比例折算。
    public func offsetFor(line: String, newHeight: Int) -> Int {
        guard Self.fingerprint(of: line) == fingerprint, newHeight > 0, height > 0 else { return 0 }
        let scaled = (Double(offset) / Double(height) * Double(newHeight)).rounded()
        return Int(min(max(scaled, 0), Double(newHeight - 1)))
    }
}

public enum HistoryKind: String, Codable, Sendable {
    case artwork
    case user
    case novel
}

public struct HistoryEntry: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let kind: HistoryKind
    public let title: String
    public let cover: String
    public let ts: Int64
    public let progress: NovelProgress?
    public let authorId: Int64
    public let tags: [String]

    public var ident: String { "\(kind.rawValue):\(id)" }

    public init(
        id: String,
        kind: HistoryKind,
        title: String,
        cover: String,
        ts: Int64,
        progress: NovelProgress? = nil,
        authorId: Int64 = 0,
        tags: [String] = []
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.cover = cover
        self.ts = ts
        self.progress = progress
        self.authorId = authorId
        self.tags = tags
    }

    func withProgress(_ progress: NovelProgress?) -> HistoryEntry {
        HistoryEntry(
            id: id,
            kind: kind,
            title: title,
            cover: cover,
            ts: ts,
            progress: progress,
            authorId: authorId,
            tags: tags
        )
    }
}

/// 浏览历史与小说断点的纯规则 + JSON 编解码（对应 Android 原版 `HistoryRecords`）。
public enum HistoryRecords {
    public static let LIMIT = 200

    public static func encode(_ entries: [HistoryEntry]) -> String {
        let array: [[String: Any]] = entries.map { entry in
            var row: [String: Any] = [
                "id": entry.id,
                "kind": entry.kind.rawValue,
                "title": entry.title,
                "cover": entry.cover,
                "ts": entry.ts,
            ]
            if entry.kind == .novel || entry.kind == .artwork {
                if let progress = entry.progress {
                    row["position"] = [
                        "paragraph": progress.paragraph,
                        "count": progress.count,
                        "hash": progress.fingerprint,
                        "offset": progress.offset,
                        "height": progress.height,
                    ]
                }
                row["author"] = entry.authorId
                row["tags"] = entry.tags
            }
            return row
        }
        guard let data = try? JSONSerialization.data(withJSONObject: array),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    public static func decode(_ raw: String?) -> [HistoryEntry] {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let data = raw.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            return []
        }
        var entries: [HistoryEntry] = []
        for item in array {
            guard let row = item as? [String: Any],
                  let kindRaw = row["kind"] as? String,
                  let kind = HistoryKind(rawValue: kindRaw.lowercased()),
                  let idRaw = row["id"] as? String ?? (row["id"] as? NSNumber).map({ $0.stringValue }),
                  let numericId = Int64(idRaw), numericId > 0 else { continue }
            let progress: NovelProgress?
            if let pos = row["position"] as? [String: Any] {
                func number(_ key: String) -> Int? {
                    if let n = pos[key] as? NSNumber { return n.intValue }
                    if let s = pos[key] as? String { return Int(s) }
                    return nil
                }
                if let paragraph = number("paragraph"), let count = number("count"),
                   let hash = number("hash"), let offset = number("offset"), let height = number("height") {
                    progress = NovelProgress(
                        paragraph: paragraph,
                        count: count,
                        fingerprint: hash,
                        offset: offset,
                        height: height
                    )
                } else {
                    progress = nil
                }
            } else {
                progress = nil
            }
            let ts = (row["ts"] as? NSNumber)?.int64Value ?? Int64(row["ts"] as? String ?? "") ?? 0
            let authorId = (row["author"] as? NSNumber)?.int64Value ?? Int64(row["author"] as? String ?? "") ?? 0
            let tags = (row["tags"] as? [Any])?.compactMap { $0 as? String } ?? []
            entries.append(HistoryEntry(
                id: idRaw,
                kind: kind,
                title: row["title"] as? String ?? "",
                cover: row["cover"] as? String ?? "",
                ts: ts,
                progress: progress,
                authorId: authorId,
                tags: tags
            ))
        }
        entries.sort { $0.ts > $1.ts }
        var seen = Set<String>()
        return entries.filter { seen.insert($0.ident).inserted }.prefix(LIMIT).map { $0 }
    }

    public static func opened(_ entries: [HistoryEntry], entry: HistoryEntry) -> [HistoryEntry] {
        let current = entry.withProgress(entries.first { $0.kind == entry.kind && $0.id == entry.id }?.progress)
        return Array(([current] + entries.filter { !($0.kind == entry.kind && $0.id == entry.id) }).prefix(LIMIT))
    }

    /// 不改变浏览时间；旧页面退场、清空历史后迟到的回调不能覆盖新进度。
    public static func save(
        _ entries: [HistoryEntry],
        session: HistoryEntry,
        progress: NovelProgress?
    ) -> [HistoryEntry] {
        guard let index = entries.firstIndex(where: {
            $0.kind == .novel && $0.id == session.id && $0.ts == session.ts
        }) else { return entries }
        if entries[index].progress == progress { return entries }
        var next = entries
        next[index] = next[index].withProgress(progress)
        return next
    }
}
