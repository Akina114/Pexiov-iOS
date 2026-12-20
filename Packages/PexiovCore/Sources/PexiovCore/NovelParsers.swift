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
        base.content = PixivParsers.stringOrEmpty(obj, "content")
        base.characterCount = PixivParsers.intOrZero(obj, "characterCount")
        base.readingTime = PixivParsers.intOrZero(obj, "readingTime")
        base.viewCount = PixivParsers.intOrZero(obj, "viewCount")
        base.bookmarkCount = PixivParsers.intOrZero(obj, "bookmarkCount")
        let seriesId = series.map { PixivParsers.int64OrZero($0, "seriesId") } ?? 0
        base.seriesId = seriesId > 0 ? seriesId : nil
        let seriesTitle = series.map { PixivParsers.stringOrEmpty($0, "title") } ?? ""
        base.seriesTitle = seriesTitle.isEmpty ? nil : seriesTitle
        let order = series.map { PixivParsers.intOrZero($0, "order") } ?? 0
        base.seriesOrder = order > 0 ? order : nil
        return base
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
        return Novel(
            id: id,
            title: PixivParsers.stringOrEmpty(obj, "title"),
            userName: PixivParsers.stringOrEmpty(obj, "userName"),
            userId: Int64(PixivParsers.stringOrEmpty(obj, "userId")) ?? 0,
            description: cleanText(PixivParsers.stringOrEmpty(obj, "description")),
            tags: readTags(obj),
            textCount: PixivParsers.intOrZero(obj, "textCount"),
            bookmarkCount: PixivParsers.intOrZero(obj, "bookmarkCount"),
            coverUrl: cover,
            createDate: PixivParsers.stringOrEmpty(obj, "createDate"),
            isOriginal: isOriginal
        )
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
