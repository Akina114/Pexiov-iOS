import Foundation

/// 一个标签的元信息（网页 `ajax/search/tags/{tag}` 的 `pixpedia` 块）。
public struct TagInfo: Equatable, Hashable, Sendable {
    public var tag: String
    public var abstract: String
    public var coverUrl: String
    /// 是否有官方 pixpedia 词条（没有时 abstract 为空，前端不展示简介卡）。
    public var hasPixpedia: Bool

    public init(tag: String, abstract: String = "", coverUrl: String = "", hasPixpedia: Bool = false) {
        self.tag = tag
        self.abstract = abstract
        self.coverUrl = coverUrl
        self.hasPixpedia = hasPixpedia
    }
}

public enum TagInfoParsers {
    public static func parse(_ body: String, fallbackTag: String) -> TagInfo? {
        guard let root = PixivParsers.parseObject(body),
              let b = root["body"] as? [String: Any] else { return nil }
        let rawTag = PixivParsers.stringOrEmpty(b, "tag").trimmingCharacters(in: .whitespacesAndNewlines)
        let tag = rawTag.isEmpty ? fallbackTag : rawTag
        let pixpedia = b["pixpedia"] as? [String: Any]
        let abstract = pixpedia.map { PixivParsers.stringOrEmpty($0, "abstract") } ?? ""
        let cover = pixpedia.map { PixivParsers.stringOrEmpty($0, "image") } ?? ""
        let trimmedAbstract = abstract.trimmingCharacters(in: .whitespacesAndNewlines)
        return TagInfo(
            tag: tag,
            abstract: abstract,
            coverUrl: cover,
            hasPixpedia: pixpedia != nil && !trimmedAbstract.isEmpty
        )
    }
}
