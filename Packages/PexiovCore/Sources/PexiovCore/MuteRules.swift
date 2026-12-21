import Foundation

/// 本地屏蔽规则（对应 Android 原版 `data/MuteStore.kt` / `MuteRules.kt`）：
/// 只存本机，不修改账号关注、收藏或远端屏蔽列表。
public enum MuteKind: String, Codable, Sendable {
    case user, tag, work, novel
}

public struct MuteEntry: Codable, Hashable, Sendable {
    public let kind: MuteKind
    public let value: String
    public let label: String

    public var key: String { "\(kind.rawValue):\(value)" }

    public init?(kind: MuteKind, raw: String, label: String) {
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .tag:
            let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalized.isEmpty else { return nil }
            self.kind = kind
            self.value = normalized
            let display = trimmedLabel.lowercased() != normalized ? raw : label
            self.label = display.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? normalized : display.trimmingCharacters(in: .whitespacesAndNewlines)
        default:
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let id = Int64(trimmed), id > 0 else { return nil }
            self.kind = kind
            self.value = String(id)
            self.label = trimmedLabel.isEmpty ? String(id) : trimmedLabel
        }
    }

    public static func user(id: Int64, name: String) -> MuteEntry? {
        MuteEntry(kind: .user, raw: String(id), label: name)
    }

    public static func work(id: Int64, title: String) -> MuteEntry? {
        MuteEntry(kind: .work, raw: String(id), label: title)
    }

    public static func novel(id: Int64, title: String) -> MuteEntry? {
        MuteEntry(kind: .novel, raw: String(id), label: title)
    }

    public static func tag(name: String) -> MuteEntry? {
        MuteEntry(kind: .tag, raw: name, label: name)
    }
}

public struct MuteRules: Equatable, Sendable {
    public private(set) var entries: [MuteEntry]

    private let users: Set<Int64>
    private let works: Set<Int64>
    private let novels: Set<Int64>
    private let tags: Set<String>

    public init(entries: [MuteEntry] = []) {
        self.entries = entries
        var users = Set<Int64>()
        var works = Set<Int64>()
        var novels = Set<Int64>()
        var tags = Set<String>()
        for entry in entries {
            switch entry.kind {
            case .user: if let id = Int64(entry.value) { users.insert(id) }
            case .work: if let id = Int64(entry.value) { works.insert(id) }
            case .novel: if let id = Int64(entry.value) { novels.insert(id) }
            case .tag: tags.insert(entry.value)
            }
        }
        self.users = users
        self.works = works
        self.novels = novels
        self.tags = tags
    }

    public func hiddenUser(_ id: Int64) -> Bool { users.contains(id) }

    public func hiddenTag(_ name: String) -> Bool {
        !tags.isEmpty && tags.contains(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    public func hidden(id: Int64, userId: Int64, tags: [String], novel: Bool = false) -> Bool {
        if (novel ? novels : works).contains(id) { return true }
        if users.contains(userId) { return true }
        return !self.tags.isEmpty && tags.contains(where: hiddenTag)
    }

    public func contains(_ entry: MuteEntry) -> Bool {
        switch entry.kind {
        case .user: if let id = Int64(entry.value) { return users.contains(id) }
        case .work: if let id = Int64(entry.value) { return works.contains(id) }
        case .novel: if let id = Int64(entry.value) { return novels.contains(id) }
        case .tag: return tags.contains(entry.value)
        }
        return false
    }

    public func update(_ entry: MuteEntry, muted: Bool) -> MuteRules {
        if contains(entry) == muted { return self }
        if muted {
            return MuteRules(entries: [entry] + entries)
        }
        return MuteRules(entries: entries.filter { $0.key != entry.key })
    }

    /// 编码为 JSON 字符串（`[{kind,value,label}]`），供 UserDefaults 持久化。
    public func encode() -> String {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(entries),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    public static func decode(_ json: String?) -> MuteRules {
        guard let json, !json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let data = json.data(using: .utf8) else { return MuteRules() }
        struct Raw: Decodable { let kind: String; let value: String; let label: String? }
        guard let rawList = try? JSONDecoder().decode([Raw].self, from: data) else { return MuteRules() }
        var seen = Set<String>()
        var entries: [MuteEntry] = []
        for raw in rawList {
            guard let kind = MuteKind(rawValue: raw.kind),
                  let entry = MuteEntry(kind: kind, raw: raw.value, label: raw.label ?? ""),
                  seen.insert(entry.key).inserted else { continue }
            entries.append(entry)
        }
        return MuteRules(entries: entries)
    }
}
