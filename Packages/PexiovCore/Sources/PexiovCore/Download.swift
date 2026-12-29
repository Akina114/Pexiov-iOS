import CoreFoundation
import Foundation

/// 保存到相册 / 应用下载目录时的文件名（对应原版 `data/SaveFileName.kt`）。
public enum SaveFileName {
    private static let illegal = try! NSRegularExpression(pattern: "[\\\\/:*?\"<>|\\u0000-\\u001F]")
    private static let spaces = try! NSRegularExpression(pattern: "\\s+")

    /// `renamed` 关闭时退回旧的 `pixiv_{id}_p{page}`。
    public static func base(title: String, userName: String, id: Int64, page: Int, renamed: Bool = true) -> String {
        if !renamed {
            return id > 0 ? "pixiv_\(id)_p\(page)" : "pixiv_p\(page)"
        }
        var parts: [String] = []
        let artist = clean(userName)
        if !artist.isEmpty { parts.append(artist) }
        let name = clean(title)
        if !name.isEmpty { parts.append(name) }
        parts.append(id > 0 ? "\(id)_p\(page)" : "p\(page)")
        return parts.joined(separator: " - ")
    }

    /// 类型目录名：插画 / 漫画 / 动图。
    public static func typeFolder(_ type: Int) -> String {
        switch type {
        case 1: return "漫画"
        case 2: return "动图"
        default: return "插画"
        }
    }

    /// 小说固定目录名（与插画/漫画/动图保持一致，不随界面语言漂移）。
    public static let novelFolder = "小说"

    /// 图片的二级目录；`byType` 关掉时返回空串，直接落在根目录下。
    public static func imageSubDir(type: Int, byType: Bool) -> String {
        byType ? typeFolder(type) : ""
    }

    /// 小说的二级目录；`byType` 关掉时返回空串。
    public static func novelSubDir(byType: Bool) -> String {
        byType ? novelFolder : ""
    }

    /// 清掉非法字符与多余空白，单段最多 48 个字。
    private static func clean(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = trimmed as NSString
        let full = NSRange(location: 0, length: ns.length)
        let replaced = illegal.stringByReplacingMatches(in: trimmed, range: full, withTemplate: "_")
        let squeezed = spaces.stringByReplacingMatches(
            in: replaced,
            range: NSRange(location: 0, length: (replaced as NSString).length),
            withTemplate: " "
        )
        return String(squeezed.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
    }
}

/// 结构化下载失败原因：落盘存语言无关编码（`code:*`），展示时按当前界面语言本地化。
/// 向后兼容旧版持久化里的纯文本错误串（解码为 `.custom`）。
public enum DownloadFailureReason: Error, Hashable, Sendable {
    case noOriginalURL
    case emptyResponse
    case noPhotoPermission
    case cannotConnectImageServer
    case timedOut
    case transferInterrupted
    case networkError
    case http(Int)
    case saveFailed
    case custom(String)

    public var encoded: String {
        switch self {
        case .noOriginalURL: return "code:no_original_url"
        case .emptyResponse: return "code:empty_response"
        case .noPhotoPermission: return "code:no_photo_permission"
        case .cannotConnectImageServer: return "code:cannot_connect_image_server"
        case .timedOut: return "code:timed_out"
        case .transferInterrupted: return "code:transfer_interrupted"
        case .networkError: return "code:network_error"
        case .http(let status): return "code:http:\(status)"
        case .saveFailed: return "code:save_failed"
        case .custom(let message): return message
        }
    }

    public init(encoded: String) {
        switch encoded {
        case "code:no_original_url": self = .noOriginalURL
        case "code:empty_response": self = .emptyResponse
        case "code:no_photo_permission": self = .noPhotoPermission
        case "code:cannot_connect_image_server": self = .cannotConnectImageServer
        case "code:timed_out": self = .timedOut
        case "code:transfer_interrupted": self = .transferInterrupted
        case "code:network_error": self = .networkError
        case "code:save_failed": self = .saveFailed
        default:
            if encoded.hasPrefix("code:http:"),
               let status = Int(encoded.dropFirst("code:http:".count)) {
                self = .http(status)
            } else {
                self = .custom(encoded)
            }
        }
    }

    public var localizedMessage: String {
        switch self {
        case .noOriginalURL: return L10n.commonNoOriginalImageUrlAvailable
        case .emptyResponse: return L10n.commonEmptyResponse
        case .noPhotoPermission: return L10n.downloadNoPermissionToAddTo
        case .cannotConnectImageServer: return L10n.downloadCouldnTConnectToThe
        case .timedOut: return L10n.downloadConnectionTimedOut
        case .transferInterrupted: return L10n.downloadTransferInterruptedCheckYourConnection
        case .networkError: return L10n.downloadNetworkError
        case .http(let status): return L10n.downloadCouldnTSaveImageHttp(status)
        case .saveFailed: return L10n.downloadCouldnTSaveTheImage
        case .custom(let message): return message
        }
    }
}

/// 下载队列里的一页。文件名和目录在入队时确定，重启、重试都不受后来更改的偏好影响。
public struct DownloadPage: Codable, Hashable, Sendable, Identifiable {
    public var id: Int64
    public var index: Int
    public var title: String
    public var url: String
    public var base: String
    public var dir: String
    public var saved: Bool
    public var failure: String?
    public var pendingUri: String?

    public var failureReason: DownloadFailureReason? {
        get { failure.map(DownloadFailureReason.init(encoded:)) }
        set { failure = newValue?.encoded }
    }

    /// 展示层使用的本地化失败说明（随界面语言实时更新）。
    public var localizedFailure: String? {
        failureReason?.localizedMessage
    }

    public var key: String {
        id > 0 ? "\(id)_p\(index)" : "\(url)_p\(index)"
    }

    public var ident: String { key }

    public var waiting: Bool { !saved && failure == nil }

    public init(
        id: Int64,
        index: Int,
        title: String,
        url: String,
        base: String,
        dir: String,
        saved: Bool = false,
        failure: String? = nil,
        pendingUri: String? = nil
    ) {
        self.id = id
        self.index = index
        self.title = title
        self.url = url
        self.base = base
        self.dir = dir
        self.saved = saved
        self.failure = failure
        self.pendingUri = pendingUri
    }
}

public struct DownloadProgress: Equatable, Sendable {
    public var key: String
    public var bytes: Int64
    public var total: Int64

    public init(key: String, bytes: Int64 = 0, total: Int64 = -1) {
        self.key = key
        self.bytes = bytes
        self.total = total
    }
}

public struct DownloadState: Equatable, Sendable {
    public var pages: [DownloadPage]
    public var paused: Bool

    public init(pages: [DownloadPage] = [], paused: Bool = false) {
        self.pages = pages
        self.paused = paused
    }

    public func enqueue(_ requests: [DownloadPage]) -> DownloadState {
        enqueueCount(requests).state
    }

    /// 加入下载队列并返回实际生效页数：
    /// - 已保存 / 等待中的页不重复加入；
    /// - 之前失败的页再次被请求（重新点保存）会清掉失败、按原位置重新排队；
    /// - 新页追加在队尾。
    public func enqueueCount(_ requests: [DownloadPage]) -> (state: DownloadState, added: Int) {
        var existing: [String: DownloadPage] = [:]
        for page in pages { existing[page.key] = page }
        var retryKeys = Set<String>()
        var fresh: [DownloadPage] = []
        var seenRequests = Set<String>()
        for request in requests where request.index >= 0
            && !request.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard seenRequests.insert(request.key).inserted else { continue }
            if let old = existing[request.key] {
                if old.failure != nil {
                    retryKeys.insert(old.key)
                }
            } else {
                fresh.append(request)
            }
        }
        guard !retryKeys.isEmpty || !fresh.isEmpty else { return (self, 0) }
        let updated = pages.map { page -> DownloadPage in
            guard retryKeys.contains(page.key) else { return page }
            var copy = page
            copy.failure = nil
            copy.pendingUri = nil
            return copy
        } + fresh
        return (DownloadState(pages: updated, paused: paused), retryKeys.count + fresh.count)
    }

    /// 移除一条下载记录（等待/失败/已保存均可移除；已保存文件的清理由调用方决定）。
    public func remove(_ key: String) -> DownloadState {
        DownloadState(pages: pages.filter { $0.key != key }, paused: paused)
    }

    public func retry(_ key: String? = nil) -> DownloadState {
        DownloadState(
            pages: pages.map { page in
                guard page.failure != nil, key == nil || page.key == key else { return page }
                var copy = page
                copy.failure = nil
                return copy
            },
            paused: paused
        )
    }

    public func clearCompleted() -> DownloadState {
        DownloadState(pages: pages.filter { !$0.saved }, paused: paused)
    }

    public func replace(_ page: DownloadPage) -> DownloadState {
        DownloadState(
            pages: pages.map { $0.key == page.key ? page : $0 },
            paused: paused
        )
    }
}

public enum DownloadStoreError: Error, Equatable, Sendable, LocalizedError {
    case invalid(String)

    public var errorDescription: String? {
        switch self {
        case .invalid(let reason): return reason
        }
    }
}

/// 下载记录持久化（版本 1，显式字段名；对应原版 `DownloadStore`）。
public enum DownloadStoreCodec {
    public static func encode(_ state: DownloadState) -> String {
        let rows: [[String: Any]] = state.pages.map { page in
            var row: [String: Any] = [
                "id": page.id,
                "index": page.index,
                "title": page.title,
                "url": page.url,
                "base": page.base,
                "dir": page.dir,
                "saved": page.saved,
            ]
            if let failure = page.failure { row["failure"] = failure }
            if let pending = page.pendingUri { row["pending"] = pending }
            return row
        }
        let root: [String: Any] = [
            "version": 1,
            "paused": state.paused,
            "pages": rows,
        ]
        guard JSONSerialization.isValidJSONObject(root),
              let data = try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    public static func decode(_ raw: String) throws -> DownloadState {
        guard let data = raw.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DownloadStoreError.invalid(L10n.downloadInvalidDownloadHistoryFormat)
        }
        guard let version = intValue(root["version"]), version == 1 else {
            throw DownloadStoreError.invalid(L10n.downloadUnsupportedDownloadHistoryVersion)
        }
        let paused: Bool
        if root["paused"] == nil || root["paused"] is NSNull {
            paused = false
        } else if let flag = strictBool(root["paused"]) {
            paused = flag
        } else {
            throw DownloadStoreError.invalid(L10n.downloadInvalidDownloadHistoryState)
        }
        guard let rows = root["pages"] as? [Any] else {
            throw DownloadStoreError.invalid(L10n.downloadDownloadHistoryIsMissingIts)
        }
        var pages: [DownloadPage] = []
        for value in rows {
            guard let row = value as? [String: Any],
                  let id = int64Value(row["id"]),
                  let index = intValue(row["index"]),
                  let title = row["title"] as? String,
                  let url = row["url"] as? String,
                  let base = row["base"] as? String,
                  let dir = row["dir"] as? String,
                  let saved = strictBool(row["saved"]) else {
                throw DownloadStoreError.invalid(L10n.downloadInvalidDownloadHistoryEntry)
            }
            var failure: String?
            if let raw = row["failure"], !(raw is NSNull) {
                guard let text = raw as? String else { throw DownloadStoreError.invalid(L10n.downloadInvalidDownloadFailureReason) }
                failure = text
            }
            var pending: String?
            if let raw = row["pending"], !(raw is NSNull) {
                guard let text = raw as? String else { throw DownloadStoreError.invalid(L10n.downloadInvalidTemporaryDownloadFlag) }
                pending = text
            }
            pages.append(DownloadPage(
                id: id,
                index: index,
                title: title,
                url: url,
                base: base,
                dir: dir,
                saved: saved,
                failure: failure,
                pendingUri: pending
            ))
        }
        return DownloadState(paused: paused).enqueue(pages)
    }

    private static func intValue(_ value: Any?) -> Int? {
        guard let value, !(value is NSNull) else { return nil }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            return number.intValue
        }
        if let text = value as? String { return Int(text) }
        return nil
    }

    private static func int64Value(_ value: Any?) -> Int64? {
        guard let value, !(value is NSNull) else { return nil }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            return number.int64Value
        }
        if let text = value as? String { return Int64(text) }
        return nil
    }

    private static func strictBool(_ value: Any?) -> Bool? {
        guard let value, !(value is NSNull), let number = value as? NSNumber,
              CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }
}
