import CoreFoundation
import Foundation

/// 系列标识（对应原版 `data/SeriesApi.kt` 的 `SeriesRef`）：小说 `n{id}`、漫画/插画 `m{id}`。
public struct SeriesRef: Codable, Hashable, Sendable {
    public var id: Int64
    public var title: String
    public var novel: Bool

    public var key: String { novel ? "n\(id)" : "m\(id)" }

    public init(id: Int64, title: String = "", novel: Bool) {
        self.id = id
        self.title = title
        self.novel = novel
    }
}

/// 通知 / 应用内链接 `pexiov://series/n123` 或 `/m123`。
public func seriesRefFromLink(_ raw: String) -> SeriesRef? {
    let prefix = "pexiov://series/"
    guard raw.hasPrefix(prefix) else { return nil }
    let rest = String(raw.dropFirst(prefix.count))
    guard let first = rest.first else { return nil }
    let novel: Bool
    switch first {
    case "n": novel = true
    case "m": novel = false
    default: return nil
    }
    guard let id = Int64(rest.dropFirst()), id > 0 else { return nil }
    return SeriesRef(id: id, title: "", novel: novel)
}

/// pixiv 云端追更列表（小说系列）里的一项。
public struct CloudWatchSeries: Hashable, Sendable, Identifiable {
    public var ref: SeriesRef
    public var latest: SeriesLatest?
    public var authorId: Int64

    public var id: String { ref.key }

    public init(ref: SeriesRef, latest: SeriesLatest? = nil, authorId: Int64 = 0) {
        self.ref = ref
        self.latest = latest
        self.authorId = authorId
    }
}

/// 目录、最新篇和本地快照都使用同一份显示设置。
public struct SeriesFilter: Equatable, Sendable {
    public var mature: Bool
    public var explicit: Bool
    public var ai: Bool
    public var rules: MuteRules?

    public init(mature: Bool = false, explicit: Bool = false, ai: Bool = true, rules: MuteRules? = nil) {
        self.mature = mature
        self.explicit = explicit
        self.ai = ai
        self.rules = rules
    }

    public func hiddenUser(_ id: Int64) -> Bool {
        rules?.hiddenUser(id) ?? false
    }

    public func allows(ref: SeriesRef, work: SeriesLatest) -> Bool {
        if (work.rating >= 1 && !mature) || (work.rating >= 2 && !explicit) || (work.generated && !ai) {
            return false
        }
        let hidden = rules?.hidden(id: work.id, userId: work.userId, tags: work.tags, novel: ref.novel) ?? false
        return !hidden
    }
}

/// 系列内一篇作品的摘要（用于追更架与目录行）。
public struct SeriesLatest: Equatable, Hashable, Sendable {
    public var id: Int64
    public var title: String
    public var date: String
    public var rating: Int
    public var generated: Bool
    public var userId: Int64
    public var tags: [String]

    public init(
        id: Int64,
        title: String,
        date: String,
        rating: Int,
        generated: Bool,
        userId: Int64 = 0,
        tags: [String] = []
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.rating = rating
        self.generated = generated
        self.userId = userId
        self.tags = tags
    }

    /// 发布时间毫秒；无法解析时 0。
    public var timestamp: Int64 {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var parsed = formatter.date(from: date)
        if parsed == nil {
            formatter.formatOptions = [.withInternetDateTime]
            parsed = formatter.date(from: date)
        }
        guard let parsed else { return 0 }
        return Int64(parsed.timeIntervalSince1970 * 1000)
    }
}

public struct SeriesChapter: Hashable, Sendable {
    public var summary: SeriesLatest
    public var illust: Illust?
    public var novel: Novel?

    public init(summary: SeriesLatest, illust: Illust? = nil, novel: Novel? = nil) {
        self.summary = summary
        self.illust = illust
        self.novel = novel
    }
}

/// 系列目录的一页（累积后支持续页 / 最新篇解析）。
public struct SeriesPage: Sendable {
    public var ref: SeriesRef
    public var total: Int
    public var chapters: [SeriesChapter]
    public var latest: SeriesChapter?
    public var nextUrl: String?
    public var authorId: Int64
    /// 已确认但被过滤的最新篇也算已解析，不能把较早的作品顶上来。
    public var latestResolved: Bool
    public var hiddenLatestId: Int64?
    private var visited: Set<String>

    public init(
        ref: SeriesRef,
        total: Int,
        chapters: [SeriesChapter],
        latest: SeriesChapter?,
        nextUrl: String?,
        authorId: Int64 = 0,
        visited: Set<String> = [],
        latestResolved: Bool? = nil,
        hiddenLatestId: Int64? = nil
    ) {
        self.ref = ref
        self.total = total
        self.chapters = chapters
        self.latest = latest
        self.nextUrl = nextUrl
        self.authorId = authorId
        self.visited = visited
        self.latestResolved = latestResolved ?? (latest != nil || nextUrl == nil || !ref.novel)
        self.hiddenLatestId = hiddenLatestId
    }

    /// 追加下一页目录；游标重复或缺少尾页时抛错。
    public func append(_ page: SeriesPage) throws -> SeriesPage {
        guard ref.key == page.ref.key else {
            throw SeriesError.invalidResponse(L10n.seriesSeriesPaginationMismatch)
        }
        guard let currentNext = nextUrl else {
            throw SeriesError.invalidResponse(L10n.seriesSeriesHasNoNextPage)
        }
        var seen = visited
        seen.insert(currentNext)
        var cursor = page.nextUrl
        if let next = cursor, seen.contains(next) {
            cursor = nil
        }
        guard cursor != nil || latestResolved || page.latestResolved else {
            throw SeriesError.invalidResponse(L10n.seriesSeriesListIsMissingThe)
        }
        let excluded = hiddenLatestId ?? page.hiddenLatestId
        var merged: [SeriesChapter] = []
        var seenIds = Set<Int64>()
        for chapter in chapters + page.chapters {
            if let excluded, chapter.summary.id == excluded { continue }
            if seenIds.insert(chapter.summary.id).inserted { merged.append(chapter) }
        }
        var copy = self
        copy.chapters = merged
        copy.hiddenLatestId = excluded
        copy.latest = latestResolved ? latest : page.latest
        copy.latestResolved = latestResolved || page.latestResolved
        copy.nextUrl = cursor
        copy.visited = seen
        return copy
    }
}

public enum SeriesError: Error, Equatable, Sendable, LocalizedError {
    case invalidResponse(String)
    case loginRequired

    public var errorDescription: String? {
        switch self {
        case .invalidResponse(let reason): return reason
        case .loginRequired: return L10n.seriesCouldnTVerifyYourSign
        }
    }
}

public func seriesError(_ error: Error) -> String {
    if let error = error as? SeriesError, error == .loginRequired {
        return error.errorDescription ?? L10n.seriesCouldnTVerifyYourSign
    }
    return ErrorText.of(error)
}

/// 系列目录 URL 构造与游标校验（不向跨站、跨系列或其他 API 发送带登录态的翻页请求）。
public enum SeriesUrl {
    public static func url(ref: SeriesRef, cursor: String? = nil) throws -> URL {
        guard ref.id > 0 else { throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesId) }
        let path = ref.novel ? "/v2/novel/series" : "/v1/illust/series"
        let parameter = ref.novel ? "series_id" : "illust_series_id"
        guard var firstComponents = URLComponents(string: "https://app-api.pixiv.net" + path) else {
            throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesUrl)
        }
        firstComponents.queryItems = [URLQueryItem(name: parameter, value: String(ref.id))]
        guard let first = firstComponents.url else {
            throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesUrl)
        }
        guard let cursor else { return first }
        guard var components = URLComponents(string: cursor),
              components.scheme == "https",
              components.host == "app-api.pixiv.net",
              components.port == nil || components.port == 443,
              components.user == nil,
              components.password == nil,
              components.fragment == nil,
              components.path == path else {
            throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesPaginationCursor)
        }
        let items = components.queryItems ?? []
        let names = items.map(\.name)
        guard items.count == Set(names).count else {
            throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesPaginationCursor)
        }
        guard items.first(where: { $0.name == parameter })?.value == String(ref.id) else {
            throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesPaginationCursor)
        }
        if let offsetText = items.first(where: { $0.name == "offset" })?.value {
            guard let offset = Int64(offsetText), offset > 0 else {
                throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesPaginationCursor)
            }
        }
        components.queryItems = items.sorted { $0.name < $1.name }
        guard let normalized = components.url, normalized != first else {
            throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesPaginationCursor)
        }
        return normalized
    }
}

/// 系列目录解析（对应原版 `SeriesApi.parse`）。
public enum SeriesParsers {
    public static func parse(ref: SeriesRef, body: String, filter: SeriesFilter) throws -> SeriesPage {
        guard ref.id > 0 else { throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesId) }
        guard let root = PixivParsers.parseObject(body) else {
            throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesResponseFormat)
        }
        if let error = root["error"], !(error is NSNull) {
            let ok: Bool
            if let flag = strictBool(error) {
                ok = !flag
            } else if let text = error as? String {
                ok = text.isEmpty || text.lowercased() == "false"
            } else {
                ok = false
            }
            guard ok else { throw SeriesError.invalidResponse(L10n.seriesSeriesRequestFailed) }
        }
        let detail = root[ref.novel ? "novel_series_detail" : "illust_series_detail"] as? [String: Any]
        if let detailIdValue = detail?["id"], !(detailIdValue is NSNull) {
            guard let detailId = Int64(text(detailIdValue)), detailId == ref.id else {
                throw SeriesError.invalidResponse(L10n.seriesSeriesDetailsDonTMatch)
            }
        }
        let detailTitle = detail.map { text($0["title"]) } ?? ""
        let resolved = SeriesRef(id: ref.id, title: detailTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ref.title : detailTitle, novel: ref.novel)
        guard let array = root[ref.novel ? "novels" : "illusts"] as? [Any] else {
            throw SeriesError.invalidResponse(L10n.seriesSeriesWorksListMissing)
        }
        let total = detail.map { number($0, ref.novel ? "content_count" : "series_work_count") } ?? 0
        let author = detail?["user"] as? [String: Any]
        let authorId = author.flatMap { Int64(text($0["id"])) } ?? 0
        let hidden = (detail.map(isHidden) ?? false)
            || (author.map(isHidden) ?? false)
            || filter.hiddenUser(authorId)
        let generated = detail.map { number($0, "novel_ai_type") == 2 || number($0, "illust_ai_type") == 2 } ?? false

        func chapter(_ item: [String: Any], rank: Int) -> SeriesChapter? {
            if hidden || isHidden(item) || (item["user"] as? [String: Any]).map(isHidden) == true {
                return nil
            }
            guard let idText = item["id"].map(text), let id = Int64(idText), id > 0 else { return nil }
            let series = item["series"] as? [String: Any]
            if let seriesId = series.flatMap({ Int64(text($0["id"])) }), seriesId > 0, seriesId != ref.id {
                return nil
            }
            let tags: [String] = (item["tags"] as? [Any])?.compactMap { value in
                if let obj = value as? [String: Any] { return text(obj["name"]) }
                if value is NSNull { return nil }
                return textValue(value)
            } ?? []
            var rating = max(detail.map { number($0, "x_restrict") } ?? 0, number(item, "x_restrict"))
            if tags.contains(where: { $0.caseInsensitiveCompare("R-18G") == .orderedSame }) {
                rating = max(rating, 2)
            } else if tags.contains(where: { $0.caseInsensitiveCompare("R-18") == .orderedSame }) {
                rating = max(rating, 1)
            }
            let ai = generated || number(item, "ai_type") == 2
                || number(item, ref.novel ? "novel_ai_type" : "illust_ai_type") == 2
            let user = item["user"] as? [String: Any] ?? author
            let userId = user.flatMap { Int64(text($0["id"])) }.flatMap { $0 > 0 ? $0 : nil } ?? authorId
            let summary = SeriesLatest(
                id: id,
                title: text(item["title"]),
                date: text(item["create_date"]),
                rating: rating,
                generated: ai,
                userId: userId,
                tags: tags
            )
            guard filter.allows(ref: resolved, work: summary) else { return nil }
            let images = item["image_urls"] as? [String: Any]
            let medium = images.map { text($0["medium"]) } ?? ""
            let square = images.map { text($0["square_medium"]) } ?? ""
            let cover = medium.isEmpty ? square : medium
            let orderValue = number(item, "content_order")
            let seriesOrderValue = series.map { number($0, "order") } ?? 0
            let order = orderValue > 0 ? orderValue : (seriesOrderValue > 0 ? seriesOrderValue : 0)
            if ref.novel {
                var description = text(item["caption"])
                    .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if description.isEmpty { description = "" }
                let novel = Novel(
                    id: id,
                    title: summary.title,
                    userName: user.map { text($0["name"]) } ?? "",
                    userId: userId,
                    description: description,
                    tags: tags,
                    textCount: number(item, "text_length"),
                    bookmarkCount: number(item, "total_bookmarks"),
                    coverUrl: cover,
                    createDate: summary.date,
                    isOriginal: flag(item, "is_original"),
                    xRestrict: rating,
                    seriesId: ref.id,
                    seriesTitle: resolved.title,
                    seriesOrder: order > 0 ? order : nil,
                    viewCount: number(item, "total_view")
                )
                return SeriesChapter(summary: summary, novel: novel)
            }
            let base = PixivParsers.parseAppIllust(item, rank: rank)
            var illust = base
            illust.userId = userId
            illust.userName = user.map { text($0["name"]) } ?? ""
            illust.tags = tags
            illust.thumbUrl = cover
            switch text(item["type"]) {
            case "illust": illust.type = 0
            case "ugoira": illust.type = 2
            default: illust.type = 1
            }
            let pageCount = number(item, "page_count")
            if pageCount > 0 { illust.pageCount = pageCount }
            illust.createDate = summary.date
            illust.xRestrict = rating
            illust.aiType = ai ? 2 : base.aiType
            illust.seriesId = ref.id
            illust.seriesTitle = resolved.title
            illust.seriesOrder = order
            return SeriesChapter(summary: summary, illust: illust)
        }

        let latestKey = ref.novel ? "novel_series_latest_novel" : "illust_series_latest_illust"
        let nextUrl: String?
        if hidden {
            nextUrl = nil
        } else if let rawNext = root["next_url"], !(rawNext is NSNull) {
            guard let nextText = rawNext as? String else {
                throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesPageUrl)
            }
            let trimmed = nextText.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                nextUrl = nil
            } else {
                nextUrl = try SeriesUrl.url(ref: ref, cursor: trimmed).absoluteString
            }
        } else {
            nextUrl = nil
        }

        let explicitValue = root[latestKey]
        var explicit: [String: Any]?
        if let value = explicitValue, !(value is NSNull) {
            guard let obj = value as? [String: Any] else {
                throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesLatestChapterFormat)
            }
            explicit = obj
        }
        let candidate: [String: Any]?
        if hidden {
            candidate = nil
        } else if let explicit {
            candidate = explicit
        } else if !ref.novel {
            candidate = array.first as? [String: Any]
        } else if nextUrl == nil {
            candidate = array.last as? [String: Any]
        } else {
            candidate = nil
        }
        if let candidate {
            guard let idText = candidate["id"].map(text), let id = Int64(idText), id > 0 else {
                throw SeriesError.invalidResponse(L10n.seriesSeriesLatestChapterMissingId)
            }
            if let series = candidate["series"] as? [String: Any],
               let seriesId = Int64(text(series["id"])), seriesId != 0, seriesId != ref.id {
                throw SeriesError.invalidResponse(L10n.seriesSeriesLatestChapterMismatch)
            }
        }
        let items: [SeriesChapter?] = array.enumerated().map { index, value in
            guard let obj = value as? [String: Any] else { return nil }
            return chapter(obj, rank: index + 1)
        }
        let explicitId = explicit.flatMap { Int64(text($0["id"])) }
        let latest: SeriesChapter?
        if hidden {
            latest = nil
        } else if let explicit {
            let index = array.firstIndex { value in
                guard let obj = value as? [String: Any] else { return false }
                return Int64(text(obj["id"])) == explicitId
            }
            if let chapterValue = chapter(explicit, rank: 1) {
                if let index, items.indices.contains(index), let indexed = items[index] {
                    latest = indexed
                } else {
                    latest = chapterValue
                }
            } else {
                latest = nil
            }
        } else if !ref.novel {
            latest = items.first ?? nil
        } else if nextUrl == nil {
            latest = items.last ?? nil
        } else {
            latest = nil
        }
        var works: [SeriesChapter] = []
        var seen = Set<Int64>()
        for item in items.compactMap({ $0 }) {
            if latest == nil, let explicitId, item.summary.id == explicitId { continue }
            if seen.insert(item.summary.id).inserted { works.append(item) }
        }
        return SeriesPage(
            ref: resolved,
            total: total,
            chapters: works,
            latest: latest,
            nextUrl: nextUrl,
            authorId: authorId,
            latestResolved: explicit != nil || !ref.novel || nextUrl == nil,
            hiddenLatestId: latest == nil ? explicitId : nil
        )
    }

    // MARK: - 内部工具

    private static func text(_ value: Any?) -> String {
        guard let value, !(value is NSNull) else { return "" }
        if let string = value as? String { return string }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return number.boolValue ? "true" : "false"
            }
            return number.stringValue
        }
        return ""
    }

    private static func textValue(_ value: Any) -> String {
        text(value)
    }

    private static func number(_ obj: [String: Any], _ key: String) -> Int {
        Int(text(obj[key])) ?? 0
    }

    private static func flag(_ obj: [String: Any], _ key: String) -> Bool {
        let value = text(obj[key]).lowercased()
        return value == "1" || value == "true"
    }

    private static func isHidden(_ obj: [String: Any]) -> Bool {
        let visible = text(obj["visible"]).lowercased()
        if visible == "0" || visible == "false" { return true }
        if flag(obj, "is_muted") { return true }
        if flag(obj, "is_x_restricted") || flag(obj, "is_X_restricted") { return true }
        if flag(obj, "is_access_blocking_user") { return true }
        return false
    }

    private static func strictBool(_ value: Any?) -> Bool? {
        guard let value, !(value is NSNull), let number = value as? NSNumber,
              CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }
}

/// 阅读进度属于具体作品，跳读最新篇不会把旧篇一起标成已读。
public struct SeriesEntry: Equatable, Sendable {
    public var owner: Int64
    public var ref: SeriesRef
    public var followedAt: Int64
    public var read: Set<Int64>
    public var latest: SeriesLatest?
    public var authorId: Int64

    public init(
        owner: Int64,
        ref: SeriesRef,
        followedAt: Int64 = 0,
        read: Set<Int64> = [],
        latest: SeriesLatest? = nil,
        authorId: Int64 = 0
    ) {
        self.owner = owner
        self.ref = ref
        self.followedAt = followedAt
        self.read = read
        self.latest = latest
        self.authorId = authorId
    }

    public var key: String { "\(owner)/\(ref.key)" }
    public var followed: Bool { followedAt > 0 }
    public var unread: Bool {
        guard let latest else { return false }
        return !read.contains(latest.id)
    }

    public func mark(_ id: Int64) -> SeriesEntry {
        guard id > 0, !read.contains(id) else { return self }
        var copy = self
        copy.read.insert(id)
        return copy
    }

    public func unfollow() -> SeriesEntry {
        var copy = self
        copy.followedAt = 0
        copy.latest = nil
        return copy
    }

    public func refresh(_ page: SeriesPage) -> SeriesEntry? {
        guard ref.key == page.ref.key else { return nil }
        var copy = self
        copy.ref = page.ref
        if page.latestResolved {
            copy.latest = page.latest?.summary
        }
        let pageAuthor = page.authorId
        let latestAuthor = page.latest?.summary.userId ?? 0
        if pageAuthor > 0 {
            copy.authorId = pageAuthor
        } else if latestAuthor > 0 {
            copy.authorId = latestAuthor
        }
        return copy
    }
}

/// 追更架排序与本地持久化（对应原版 `SeriesLibrary`）。
public enum SeriesLibrary {
    public static func shelf(items: [SeriesEntry], owner: Int64, filter: SeriesFilter) -> [SeriesEntry] {
        items.compactMap { entry -> SeriesEntry? in
            guard entry.owner == owner, entry.followed, !filter.hiddenUser(entry.authorId) else { return nil }
            var copy = entry
            if let latest = copy.latest, !filter.allows(ref: copy.ref, work: latest) {
                copy.latest = nil
            }
            return copy
        }
        .sorted { lhs, rhs in
            if lhs.unread != rhs.unread { return lhs.unread }
            let leftDate = lhs.latest?.timestamp ?? 0
            let rightDate = rhs.latest?.timestamp ?? 0
            if leftDate != rightDate { return leftDate > rightDate }
            return lhs.followedAt > rhs.followedAt
        }
    }

    public static func encode(_ entries: [SeriesEntry]) -> String {
        let rows: [[String: Any]] = entries.map { entry in
            var row: [String: Any] = [
                "owner": entry.owner,
                "id": entry.ref.id,
                "title": entry.ref.title,
                "novel": entry.ref.novel,
                "since": entry.followedAt,
                "author": entry.authorId,
                "read": entry.read.sorted(),
            ]
            if let latest = entry.latest {
                row["work"] = latest.id
                row["name"] = latest.title
                row["date"] = latest.date
                row["rating"] = latest.rating
                row["ai"] = latest.generated
                row["user"] = latest.userId
                row["tags"] = latest.tags
            }
            return row
        }
        guard JSONSerialization.isValidJSONObject(rows),
              let data = try? JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    /// 关键身份与进度损坏时抛错，由调用方保留原文件而不是用空架覆盖。
    public static func decode(_ raw: String) throws -> [String: SeriesEntry] {
        guard let data = raw.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw SeriesError.invalidResponse(L10n.seriesInvalidFollowRecordFormat)
        }
        var result: [String: SeriesEntry] = [:]
        for value in array {
            guard let row = value as? [String: Any] else {
                throw SeriesError.invalidResponse(L10n.seriesInvalidFollowRecordFormat)
            }
            func field(_ key: String) -> String? {
                guard let raw = row[key], !(raw is NSNull) else { return nil }
                if let text = raw as? String { return text }
                if let number = raw as? NSNumber {
                    if CFGetTypeID(number) == CFBooleanGetTypeID() {
                        return number.boolValue ? "true" : "false"
                    }
                    return number.stringValue
                }
                return nil
            }
            func requiredId(_ key: String) throws -> Int64 {
                guard let text = field(key), let id = Int64(text), id > 0 else {
                    throw SeriesError.invalidResponse(L10n.seriesFollowRecordMissing(key))
                }
                return id
            }
            let owner = try requiredId("owner")
            let seriesId = try requiredId("id")
            let novelText = field("novel")
            let novel: Bool
            switch novelText {
            case "true": novel = true
            case "false": novel = false
            default: throw SeriesError.invalidResponse(L10n.seriesInvalidFollowRecordType)
            }
            guard let sinceText = field("since"), let followedAt = Int64(sinceText), followedAt >= 0 else {
                throw SeriesError.invalidResponse(L10n.seriesInvalidFollowRecordTimestamp)
            }
            let author: Int64 = {
                guard let text = field("author"), let value = Int64(text), value > 0 else { return 0 }
                return value
            }()
            let latest: SeriesLatest? = {
                guard field("work") != nil else { return nil }
                guard let work = try? requiredId("work"),
                      let ratingText = field("rating"), let rating = Int(ratingText), rating >= 0,
                      let aiText = field("ai") else { return nil }
                let generated: Bool
                switch aiText {
                case "true": generated = true
                case "false": generated = false
                default: return nil
                }
                let user: Int64
                if let text = field("user"), let value = Int64(text), value > 0 {
                    user = value
                } else {
                    user = author
                }
                let tags = (row["tags"] as? [Any])?.compactMap { $0 as? String } ?? []
                return SeriesLatest(
                    id: work,
                    title: field("name") ?? "",
                    date: field("date") ?? "",
                    rating: rating,
                    generated: generated,
                    userId: user,
                    tags: tags
                )
            }()
            guard let readValues = row["read"] as? [Any] else {
                throw SeriesError.invalidResponse(L10n.seriesFollowReadingProgressMissing)
            }
            var read = Set<Int64>()
            for item in readValues {
                let textValue: String?
                if let string = item as? String { textValue = string }
                else if let number = item as? NSNumber { textValue = number.stringValue }
                else { textValue = nil }
                guard let textValue, let id = Int64(textValue), id > 0 else {
                    throw SeriesError.invalidResponse(L10n.seriesInvalidFollowRecordReadingProgress)
                }
                read.insert(id)
            }
            let entry = SeriesEntry(
                owner: owner,
                ref: SeriesRef(id: seriesId, title: field("title") ?? "", novel: novel),
                followedAt: followedAt,
                read: read,
                latest: latest,
                authorId: author
            )
            guard result[entry.key] == nil else {
                throw SeriesError.invalidResponse(L10n.seriesDuplicateFollowRecord)
            }
            result[entry.key] = entry
        }
        return result
    }
}
