import Foundation

/// 收藏快照的文件存储（Application Support/PexiovFavorites/）与旧 UserDefaults 迁移。
/// 大体积 `[Illust]` 快照不再写入 UserDefaults；所有写入使用原子替换。
public struct FavoritesSnapshotStore: Sendable {
    public enum FileName: String, CaseIterable, Sendable {
        case device = "device.json"
        case copies = "copies.json"
        case privateCopies = "private-copies.json"
        case pendingUpload = "pending-upload.json"
    }

    public struct LoadResult: Sendable, Equatable {
        public var device: [Illust]
        public var copies: [Int64: [Illust]]
        public var privateCopies: [Int64: [Illust]]
        public var pendingUpload: Set<Int64>?
        public var removeLegacyDeviceKey: Bool
        public var removeLegacyCopiesKey: Bool
        public var removeLegacyPrivateCopiesKey: Bool
        public var removeLegacyPendingKey: Bool
        public var errors: [String]

        public var pendingWasPresent: Bool { pendingUpload != nil }
    }

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// 默认目录：`Application Support/PexiovFavorites/`。
    public static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("PexiovFavorites", isDirectory: true)
    }

    public func url(for name: FileName) -> URL {
        directory.appendingPathComponent(name.rawValue)
    }

    public func fileExists(_ name: FileName) -> Bool {
        FileManager.default.fileExists(atPath: url(for: name).path)
    }

    /// 原子写入（自动创建父目录）。
    public func write(_ data: Data, to name: FileName) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url(for: name), options: .atomic)
    }

    /// 读取新文件；缺失、损坏或旧 UserDefaults 存在时按口径迁移，仅在迁移文件写入成功后
    /// 才标记可清理对应旧键，避免迁移失败丢数据。
    public func loadOrMigrate(
        legacyDevice: Data?,
        legacyCopies: Data?,
        legacyPrivateCopies: Data?,
        legacyPending: Data?
    ) -> LoadResult {
        var errors: [String] = []

        let deviceOutcome = migrateValue(
            .device,
            legacy: legacyDevice,
            decode: Self.decodeDevice,
            encode: Self.encodeDevice,
            errors: &errors
        )
        let copiesOutcome = migrateValue(
            .copies,
            legacy: legacyCopies,
            decode: Self.decodeCopies,
            encode: Self.encodeCopies,
            errors: &errors
        )
        let privateOutcome = migrateValue(
            .privateCopies,
            legacy: legacyPrivateCopies,
            decode: Self.decodeCopies,
            encode: Self.encodeCopies,
            errors: &errors
        )
        let pendingOutcome = migrateValue(
            .pendingUpload,
            legacy: legacyPending,
            decode: Self.decodePending,
            encode: Self.encodePending,
            errors: &errors
        )

        return LoadResult(
            device: deviceOutcome.value ?? [],
            copies: copiesOutcome.value ?? [:],
            privateCopies: privateOutcome.value ?? [:],
            pendingUpload: pendingOutcome.value,
            removeLegacyDeviceKey: deviceOutcome.removeLegacy,
            removeLegacyCopiesKey: copiesOutcome.removeLegacy,
            removeLegacyPrivateCopiesKey: privateOutcome.removeLegacy,
            removeLegacyPendingKey: pendingOutcome.removeLegacy,
            errors: errors
        )
    }

    // MARK: - 编码 / 解码

    public static func encodeDevice(_ value: [Illust]) throws -> Data {
        try JSONEncoder().encode(value)
    }

    public static func encodeCopies(_ value: [Int64: [Illust]]) throws -> Data {
        let raw = Dictionary(uniqueKeysWithValues: value.map { (String($0.key), $0.value) })
        return try JSONEncoder().encode(raw)
    }

    public static func encodePending(_ value: Set<Int64>) throws -> Data {
        try JSONEncoder().encode(Array(value).sorted())
    }

    /// 解码本地星标列表；数据损坏返回 nil（与合法的空数组区分）。
    public static func decodeDevice(_ data: Data) -> [Illust]? {
        let decoder = JSONDecoder()
        if let list = try? decoder.decode([Illust].self, from: data) {
            var seen = Set<Int64>()
            return list.filter { $0.id > 0 && seen.insert($0.id).inserted }
        }
        // 兼容旧版逐元素解析：个别损坏元素跳过，整体仍可读。
        guard let raw = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [Any] else {
            return nil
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

    /// 解码账号收藏快照（键为 UID 字符串）；数据损坏返回 nil。
    public static func decodeCopies(_ data: Data) -> [Int64: [Illust]]? {
        guard let raw = try? JSONDecoder().decode([String: [Illust]].self, from: data) else {
            return nil
        }
        var loaded: [Int64: [Illust]] = [:]
        for (key, value) in raw {
            guard let uid = Int64(key), uid > 0 else { continue }
            var seen = Set<Int64>()
            loaded[uid] = value.filter { $0.id > 0 && seen.insert($0.id).inserted }
        }
        return loaded
    }

    /// 解码待补存 ID 列表；数据损坏返回 nil。
    public static func decodePending(_ data: Data) -> Set<Int64>? {
        guard let ids = try? JSONDecoder().decode([Int64].self, from: data) else { return nil }
        return Set(ids.filter { $0 > 0 })
    }

    // MARK: - 迁移

    private func migrateValue<Value>(
        _ name: FileName,
        legacy: Data?,
        decode: (Data) -> Value?,
        encode: (Value) throws -> Data,
        errors: inout [String]
    ) -> (value: Value?, removeLegacy: Bool) {
        let fileURL = url(for: name)
        let exists = FileManager.default.fileExists(atPath: fileURL.path)
        if exists {
            if let data = try? Data(contentsOf: fileURL), let decoded = decode(data) {
                return (decoded, false)
            }
            errors.append("\(name.rawValue) unreadable or corrupt")
            // 新文件损坏但旧键仍在：用旧数据恢复新文件，成功后才允许清理旧键。
            if let legacy, let decoded = decode(legacy) {
                do {
                    try write(try encode(decoded), to: name)
                    return (decoded, true)
                } catch {
                    errors.append("\(name.rawValue) recovery write failed: \(error.localizedDescription)")
                    return (decoded, false)
                }
            }
            return (nil, false)
        }
        guard let legacy else { return (nil, false) }
        guard let decoded = decode(legacy) else {
            errors.append("legacy \(name.rawValue) decode failed")
            return (nil, false)
        }
        do {
            try write(try encode(decoded), to: name)
            return (decoded, true)
        } catch {
            errors.append("\(name.rawValue) migration write failed: \(error.localizedDescription)")
            return (decoded, false)
        }
    }
}
