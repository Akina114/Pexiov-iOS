import Foundation

/// 小说接口的纯解析函数（只依赖 Foundation，可直接单测）。
/// 搜索：`ajax/search/novels/{word}` 的 `body.novel.data`；
/// 详情：`ajax/novel/{id}` 的 `body`（正文在 `content`，不是 `text`）。
public enum NovelParsers {

    public static func parseSearch(_ body: String) -> [Novel] {
        guard let root = PixivParsers.parseObject(body),
              let bodyObj = root["body"] as? [String: Any],
              let novel = bodyObj["novel"] as? [String: Any],
              let data = novel["data"] as? [Any] else { return [] }
        return data.enumerated().compactMap { index, element in
            guard let obj = element as? [String: Any] else { return nil }
            return parseItem(obj, rank: index + 1)
        }
    }

    public static func parseDetail(_ body: String) -> Novel? {
        guard let root = PixivParsers.parseObject(body),
              let obj = root["body"] as? [String: Any] else { return nil }
        guard var base = parseItem(obj, rank: 0) else { return nil }
        let series = obj["seriesNavData"] as? [String: Any]
        var tags = base.tags
        if let tagsObj = obj["tags"] as? [String: Any],
           let arr = tagsObj["tags"] as? [Any] {
            tags = arr.compactMap { el in
                guard let t = el as? [String: Any] else { return nil }
                let tag = PixivParsers.stringOrEmpty(t, "tag")
                return tag.isEmpty ? nil : tag
            }
        }
        base.description = cleanText(PixivParsers.stringOrEmpty(obj, "description"))
        base.tags = tags
        base.xRestrict = rating(in: obj, tags: tags, base: base.xRestrict)
        base.tagTranslations = readTagTranslations(obj)
        base.content = PixivParsers.stringOrEmpty(obj, "content")
        base.characterCount = PixivParsers.intOrZero(obj, "characterCount")
        base.readingTime = PixivParsers.intOrZero(obj, "readingTime")
        base.viewCount = PixivParsers.intOrZero(obj, "viewCount")
        base.bookmarkCount = PixivParsers.intOrZero(obj, "bookmarkCount")
        base.embeddedImages = readEmbeddedImages(obj)
        let seriesId = series.map { PixivParsers.int64OrZero($0, "seriesId") } ?? 0
        base.seriesId = seriesId > 0 ? seriesId : nil
        let seriesTitle = series.map { PixivParsers.stringOrEmpty($0, "title") } ?? ""
        base.seriesTitle = seriesTitle.isEmpty ? nil : seriesTitle
        let order = series.map { PixivParsers.intOrZero($0, "order") } ?? 0
        base.seriesOrder = order > 0 ? order : nil
        return base
    }

    /// app-api 小说列表（推荐 / 最新 / 好P友）：`novels[]` + `next_url`。
    public static func parseAppNovels(_ body: String) -> NovelBatch {
        guard let root = PixivParsers.parseObject(body) else { return NovelBatch(items: [], nextUrl: nil) }
        let bodyObj = root["body"] as? [String: Any]
        guard let array: [Any] = {
            if let top = root["novels"] as? [Any], !(root["novels"] is NSNull) { return top }
            if let inner = bodyObj?["novels"] as? [Any], !(bodyObj?["novels"] is NSNull) { return inner }
            return nil
        }() else {
            return NovelBatch(items: [], nextUrl: nil)
        }
        var next: String?
        let rootNext: Any? = (root["next_url"] is NSNull) ? nil : root["next_url"]
        let bodyNext: Any? = (bodyObj?["next_url"] is NSNull) ? nil : bodyObj?["next_url"]
        let rawNext = rootNext ?? bodyNext
        if let raw = rawNext, !(raw is NSNull), let value = raw as? String,
           !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            next = value
        }
        var seen = Set<Int64>()
        let items = array.compactMap { element -> Novel? in
            guard let obj = element as? [String: Any] else { return nil }
            return parseAppNovel(obj)
        }.filter { seen.insert($0.id).inserted }
        return NovelBatch(items: items, nextUrl: next)
    }

    /// 作者小说 id 列表：`ajax/user/{id}/profile/all` 的 `body.novels` 键（新→旧）。
    public static func parseUserNovelIds(_ body: String) -> [Int64] {
        guard let root = PixivParsers.parseObject(body),
              let bodyObj = root["body"] as? [String: Any],
              let novels = bodyObj["novels"] as? [String: Any] else { return [] }
        return novels.keys.compactMap { Int64($0) }.sorted(by: >)
    }

    /// 作者小说批量详情：`ajax/user/{id}/profile/novels` 的 `body.works`，按传入 id 顺序返回。
    public static func parseUserNovels(_ body: String, ids: [Int64]) -> [Novel] {
        guard let root = PixivParsers.parseObject(body),
              let bodyObj = root["body"] as? [String: Any],
              let works = bodyObj["works"] as? [String: Any] else { return [] }
        return ids.compactMap { id in
            guard let obj = works[String(id)] as? [String: Any] else { return nil }
            return parseItem(obj, rank: 0)
        }
    }

    /// App 内嵌 `/webview/v2/novel` 返回的 HTML 中提取 `novel: {...}` JSON 并解析。
    /// 网页版详情对 R-18 小说返回 `content: null`，这里用登录态补正文。
    public static func parseWebviewNovel(_ html: String, base: Novel? = nil) -> Novel? {
        guard let json = extractNovelJSON(html),
              let obj = PixivParsers.parseObject(json) else { return nil }
        let id = Int64(PixivParsers.stringOrEmpty(obj, "id")) ?? base?.id ?? 0
        guard id > 0 else { return nil }
        let rawTags = obj["tags"] as? [Any] ?? []
        let tags: [String] = rawTags.compactMap { element in
            if let s = element as? String { return s }
            guard let row = element as? [String: Any] else { return nil }
            let name = PixivParsers.stringOrEmpty(row, "name").isEmpty
                ? PixivParsers.stringOrEmpty(row, "tag")
                : PixivParsers.stringOrEmpty(row, "name")
            return name.isEmpty ? nil : name
        }
        let text = PixivParsers.stringOrEmpty(obj, "text")
        let title = PixivParsers.stringOrEmpty(obj, "title")
        let userName = PixivParsers.stringOrEmpty(obj, "userName").isEmpty
            ? (base?.userName ?? "")
            : PixivParsers.stringOrEmpty(obj, "userName")
        let userId = PixivParsers.int64OrZero(obj, "userId") > 0
            ? PixivParsers.int64OrZero(obj, "userId")
            : (base?.userId ?? 0)
        let cover = PixivParsers.stringOrEmpty(obj, "coverUrl").isEmpty
            ? (base?.coverUrl ?? "")
            : PixivParsers.stringOrEmpty(obj, "coverUrl")
        let caption = cleanText(PixivParsers.stringOrEmpty(obj, "caption"))
        let createDate = PixivParsers.stringOrEmpty(obj, "cdate").isEmpty
            ? (PixivParsers.stringOrEmpty(obj, "createDate").isEmpty ? (base?.createDate ?? "") : PixivParsers.stringOrEmpty(obj, "createDate"))
            : PixivParsers.stringOrEmpty(obj, "cdate")
        let seriesId: Int64?
        let rawSeries = obj["seriesId"] ?? obj["series"]
        let parsedSeries = rawSeries.flatMap { value -> Int64? in
            if let s = value as? String { return Int64(s) }
            if let n = value as? NSNumber { return n.int64Value }
            if let dict = value as? [String: Any] { return PixivParsers.int64OrZero(dict, "id") }
            return nil
        }
        seriesId = (parsedSeries ?? base?.seriesId).flatMap { $0 > 0 ? $0 : nil }
        let seriesTitle = PixivParsers.stringOrEmpty(obj, "seriesTitle").isEmpty
            ? base?.seriesTitle
            : PixivParsers.stringOrEmpty(obj, "seriesTitle")
        let seriesOrder = PixivParsers.intOrZero(obj, "seriesOrder") > 0
            ? PixivParsers.intOrZero(obj, "seriesOrder")
            : base?.seriesOrder
        let bookmarks = [PixivParsers.intOrZero(obj, "bookmarkCount"),
                         PixivParsers.intOrZero(obj, "totalBookmarks"),
                         PixivParsers.intOrZero(obj, "bookmark_count")].first { $0 > 0 } ?? (base?.bookmarkCount ?? 0)
        let charCount = [PixivParsers.intOrZero(obj, "textLength"),
                         PixivParsers.intOrZero(obj, "text_length"),
                         PixivParsers.intOrZero(obj, "characterCount")].first { $0 > 0 }
            ?? (text.isEmpty ? (base?.characterCount ?? 0) : text.count)
        let result = Novel(
            id: id,
            title: title.isEmpty ? (base?.title ?? "") : title,
            userName: userName,
            userId: userId,
            description: caption.isEmpty ? (base?.description ?? "") : caption,
            tags: tags.isEmpty ? (base?.tags ?? []) : tags,
            tagTranslations: base?.tagTranslations ?? [:],
            textCount: charCount,
            bookmarkCount: bookmarks,
            coverUrl: cover,
            createDate: createDate,
            isOriginal: (obj["isOriginal"] as? Bool) ?? base?.isOriginal ?? false,
            xRestrict: rating(in: obj, tags: tags.isEmpty ? (base?.tags ?? []) : tags, base: base?.xRestrict ?? 0),
            seriesId: seriesId,
            seriesTitle: seriesTitle,
            seriesOrder: seriesOrder,
            content: text.isEmpty ? (base?.content ?? "") : text,
            characterCount: charCount,
            readingTime: PixivParsers.intOrZero(obj, "readingTime") > 0
                ? PixivParsers.intOrZero(obj, "readingTime")
                : (base?.readingTime ?? 0),
            viewCount: [PixivParsers.intOrZero(obj, "viewCount"),
                        PixivParsers.intOrZero(obj, "total_view")].first { $0 > 0 } ?? (base?.viewCount ?? 0)
        )
        return result
    }

    /// 从 webview HTML 中按括号平衡截出 `novel: {...}` 的 JSON。
    private static func extractNovelJSON(_ html: String) -> String? {
        guard let marker = html.range(of: "novel:") else { return nil }
        var index = marker.upperBound
        while index < html.endIndex, html[index].isWhitespace { index = html.index(after: index) }
        guard index < html.endIndex, html[index] == "{" else { return nil }
        let start = index
        var depth = 0
        var inString = false
        var escaped = false
        while index < html.endIndex {
            let ch = html[index]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
            } else {
                if ch == "\"" { inString = true }
                else if ch == "{" { depth += 1 }
                else if ch == "}" {
                    depth -= 1
                    if depth == 0 { return String(html[start...index]) }
                }
            }
            index = html.index(after: index)
        }
        return nil
    }

    /// app-api 单条小说：同时兼容下划线与驼峰字段。
    private static func parseAppNovel(_ obj: [String: Any]) -> Novel? {
        let idString = PixivParsers.stringOrEmpty(obj, "id")
        guard let id = Int64(idString), id > 0 else { return nil }
        let user = obj["user"] as? [String: Any]
        let images = obj["image_urls"] as? [String: Any]
        let cover = ["medium", "large", "square_medium"]
            .map { key in images.map { PixivParsers.stringOrEmpty($0, key) } ?? "" }
            .first { !$0.isEmpty }
            ?? PixivParsers.stringOrEmpty(obj, "url")
        let series = obj["series"] as? [String: Any]
        let seriesId = PixivParsers.int64OrZero(series ?? [:], "id") > 0
            ? PixivParsers.int64OrZero(series ?? [:], "id")
            : PixivParsers.int64OrZero(obj, "seriesId")
        let seriesTitle = PixivParsers.stringOrEmpty(series ?? [:], "title")
        let seriesOrder = PixivParsers.intOrZero(obj, "seriesContentOrder")
        var tags: [String] = []
        var translations: [String: String] = [:]
        if let array = obj["tags"] as? [Any] {
            for element in array {
                if let name = element as? String {
                    tags.append(name)
                    continue
                }
                guard let row = element as? [String: Any] else { continue }
                let name = PixivParsers.stringOrEmpty(row, "name").isEmpty
                    ? PixivParsers.stringOrEmpty(row, "tag")
                    : PixivParsers.stringOrEmpty(row, "name")
                guard !name.isEmpty else { continue }
                tags.append(name)
                let translated = PixivParsers.stringOrEmpty(row, "translated_name")
                if !translated.isEmpty, translated != name { translations[name] = translated }
            }
        }
        let textCount = [PixivParsers.intOrZero(obj, "text_length"),
                         PixivParsers.intOrZero(obj, "text_count"),
                         PixivParsers.intOrZero(obj, "textCount"),
                         PixivParsers.intOrZero(obj, "characterCount")].first { $0 > 0 } ?? 0
        let bookmarks = [PixivParsers.intOrZero(obj, "total_bookmarks"),
                         PixivParsers.intOrZero(obj, "bookmark_count"),
                         PixivParsers.intOrZero(obj, "bookmarkCount")].first { $0 > 0 } ?? 0
        let isOriginal: Bool
        if let raw = obj["is_original"] ?? obj["isOriginal"], !(raw is NSNull), let value = raw as? Bool {
            isOriginal = value
        } else {
            isOriginal = false
        }
        return Novel(
            id: id,
            title: PixivParsers.stringOrEmpty(obj, "title"),
            userName: user.map { PixivParsers.stringOrEmpty($0, "name") } ?? PixivParsers.stringOrEmpty(obj, "userName"),
            userId: user.map { PixivParsers.int64OrZero($0, "id") } ?? PixivParsers.int64OrZero(obj, "userId"),
            description: cleanText(PixivParsers.stringOrEmpty(obj, "caption").isEmpty
                ? PixivParsers.stringOrEmpty(obj, "description")
                : PixivParsers.stringOrEmpty(obj, "caption")),
            tags: tags,
            tagTranslations: translations,
            textCount: textCount,
            bookmarkCount: bookmarks,
            coverUrl: cover,
            createDate: PixivParsers.stringOrEmpty(obj, "create_date").isEmpty
                ? PixivParsers.stringOrEmpty(obj, "createDate")
                : PixivParsers.stringOrEmpty(obj, "create_date"),
            isOriginal: isOriginal,
            xRestrict: rating(in: obj, tags: tags),
            seriesId: seriesId > 0 ? seriesId : nil,
            seriesTitle: seriesTitle.isEmpty
                ? (PixivParsers.stringOrEmpty(obj, "seriesTitle").isEmpty ? nil : PixivParsers.stringOrEmpty(obj, "seriesTitle"))
                : seriesTitle,
            seriesOrder: seriesOrder > 0 ? seriesOrder : nil,
            characterCount: textCount,
            readingTime: PixivParsers.intOrZero(obj, "readingTime"),
            viewCount: [PixivParsers.intOrZero(obj, "total_view"),
                        PixivParsers.intOrZero(obj, "view_count"),
                        PixivParsers.intOrZero(obj, "viewCount")].first { $0 > 0 } ?? 0
        )
    }

    private static func parseItem(_ obj: [String: Any], rank: Int) -> Novel? {
        let idString = PixivParsers.stringOrEmpty(obj, "id")
        guard let id = Int64(idString) else { return nil }
        let url = PixivParsers.stringOrEmpty(obj, "url")
        let cover = url.isEmpty ? PixivParsers.stringOrEmpty(obj, "coverUrl") : url
        let isOriginal: Bool
        if let raw = obj["isOriginal"], !(raw is NSNull), let v = raw as? Bool {
            isOriginal = v
        } else {
            isOriginal = false
        }
        let tags = readTags(obj)
        return Novel(
            id: id,
            title: PixivParsers.stringOrEmpty(obj, "title"),
            userName: PixivParsers.stringOrEmpty(obj, "userName"),
            userId: Int64(PixivParsers.stringOrEmpty(obj, "userId")) ?? 0,
            description: cleanText(PixivParsers.stringOrEmpty(obj, "description")),
            tags: tags,
            tagTranslations: readTagTranslations(obj),
            textCount: PixivParsers.intOrZero(obj, "textCount"),
            bookmarkCount: PixivParsers.intOrZero(obj, "bookmarkCount"),
            coverUrl: cover,
            createDate: PixivParsers.stringOrEmpty(obj, "createDate"),
            isOriginal: isOriginal,
            xRestrict: rating(in: obj, tags: tags)
        )
    }

    /// 正文内嵌图：`textEmbeddedImages`（上传图）与 `illusts`（pixiv 插画）两种结构。
    private static func readEmbeddedImages(_ obj: [String: Any]) -> [String: NovelEmbeddedImage] {
        var out: [String: NovelEmbeddedImage] = [:]
        func firstURL(_ urls: [String: Any], _ keys: [String]) -> String {
            for key in keys {
                let value = PixivParsers.stringOrEmpty(urls, key)
                if !value.isEmpty { return value }
            }
            return ""
        }
        if let embedded = obj["textEmbeddedImages"] as? [String: Any] {
            for (key, value) in embedded {
                guard let row = value as? [String: Any] else { continue }
                let urls = row["urls"] as? [String: Any] ?? [:]
                let display = firstURL(urls, ["480mw", "240mw", "600x600", "1200x1200", "250x250", "original"])
                let original = firstURL(urls, ["1200x1200", "original", "480mw"])
                guard !display.isEmpty else { continue }
                let id = PixivParsers.stringOrEmpty(row, "novelImageId").isEmpty
                    ? key
                    : PixivParsers.stringOrEmpty(row, "novelImageId")
                let image = NovelEmbeddedImage(
                    id: id,
                    displayUrl: display,
                    originalUrl: original.isEmpty ? display : original,
                    width: PixivParsers.intOrZero(row, "width"),
                    height: PixivParsers.intOrZero(row, "height")
                )
                out[id] = image
                if key != id { out[key] = image }
            }
        }
        if let illusts = obj["illusts"] as? [String: Any] {
            for (key, value) in illusts {
                guard let row = value as? [String: Any] else { continue }
                let images = row["images"] as? [String: Any] ?? row["urls"] as? [String: Any] ?? [:]
                let display = firstURL(images, ["medium", "small", "regular", "large", "original", "480mw"])
                let original = firstURL(images, ["original", "large", "regular", "medium", "1200x1200"])
                guard !display.isEmpty else { continue }
                let id = key
                out[id] = NovelEmbeddedImage(
                    id: id,
                    displayUrl: display,
                    originalUrl: original.isEmpty ? display : original,
                    width: PixivParsers.intOrZero(row, "width"),
                    height: PixivParsers.intOrZero(row, "height")
                )
            }
        }
        return out
    }

    /// 分级优先取接口字段，缺省时退回 R-18 / R-18G 标签。
    private static func rating(in obj: [String: Any], tags: [String], base: Int = 0) -> Int {
        var rating = max(base, max(
            PixivParsers.intOrZero(obj, "xRestrict"),
            PixivParsers.intOrZero(obj, "x_restrict")
        ))
        if tags.contains(where: { $0.caseInsensitiveCompare("R-18G") == .orderedSame }) {
            rating = max(rating, 2)
        } else if tags.contains(where: { $0.caseInsensitiveCompare("R-18") == .orderedSame }) {
            rating = max(rating, 1)
        }
        return rating
    }

    /// 搜索接口的 `tags` 是字符串数组，详情接口是 `{ tags: [{ tag }] }`，两种都认。
    private static func readTags(_ obj: [String: Any]) -> [String] {
        guard let element = obj["tags"], !(element is NSNull) else { return [] }
        if let arr = element as? [Any] {
            return arr.compactMap { el in
                if let s = el as? String { return s }
                if let o = el as? [String: Any] { return PixivParsers.stringOrEmpty(o, "tag") }
                return nil
            }
        }
        if let tagsObj = element as? [String: Any], let arr = tagsObj["tags"] as? [Any] {
            return arr.compactMap { el in
                guard let o = el as? [String: Any] else { return nil }
                return PixivParsers.stringOrEmpty(o, "tag")
            }
        }
        return []
    }

    /// 标签官方译文：`tags.tags[].translation`（键名固定 en，内容随请求语言本地化）。
    private static func readTagTranslations(_ obj: [String: Any]) -> [String: String] {
        guard let tagsObj = obj["tags"] as? [String: Any],
              let nodes = tagsObj["tags"] as? [Any] else { return [:] }
        var out: [String: String] = [:]
        for element in nodes {
            guard let row = element as? [String: Any] else { continue }
            let tag = PixivParsers.stringOrEmpty(row, "tag")
            guard !tag.isEmpty, let translation = row["translation"] as? [String: Any] else { continue }
            var value = ""
            for key in ["zh", "zh_tw", "zh-CN", "en"] {
                if let raw = translation[key] as? String,
                   !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    break
                }
            }
            if value.isEmpty {
                for (_, raw) in translation {
                    if let string = raw as? String,
                       !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        value = string.trimmingCharacters(in: .whitespacesAndNewlines)
                        break
                    }
                }
            }
            if !value.isEmpty, value != tag { out[tag] = value }
        }
        return out
    }

    /// 接口里的说明文字带 `<br />`，转成换行；其余标签清掉。
    private static func cleanText(_ raw: String) -> String {
        var text = raw
        if let br = try? NSRegularExpression(pattern: #"<br\s*/?>"#) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = br.stringByReplacingMatches(in: text, range: range, withTemplate: "\n")
        }
        if let tag = try? NSRegularExpression(pattern: #"<[^>]+>"#) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = tag.stringByReplacingMatches(in: text, range: range, withTemplate: "")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension PixivParsers {
    static func int64OrZero(_ obj: [String: Any], _ key: String) -> Int64 {
        longOrZero(obj, key)
    }
}
