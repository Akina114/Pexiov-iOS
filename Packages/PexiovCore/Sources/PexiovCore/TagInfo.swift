import Foundation

/// 一个标签的元信息（网页 `ajax/search/tags/{tag}` 的 `pixpedia` 块）。
/// pixiv 没有独立的「标签详情页」接口，这份数据就是能拿到的全部：
/// 官方简介、官方封面图、译名、读音、详述、相关标签与标签本身；作品总数由调用方另取。
public struct TagInfo: Equatable, Hashable, Sendable {
    public var tag: String
    public var abstract: String
    public var coverUrl: String
    /// 是否有官方 pixpedia 词条（没有时 abstract 为空，前端不展示简介卡）。
    public var hasPixpedia: Bool
    /// 当前界面语言的标签译名（没有就是空串）。
    public var translation: String
    /// 日文读音假名（仅 pixpedia 有）。
    public var yomigana: String
    /// 罗马字拼写（仅 pixpedia 有）。
    public var romaji: String
    /// pixpedia 详述正文（已拼成纯文本，标签片段写成 `#标签`）。
    public var description: String
    /// 同级标签（兄弟标签）。
    public var siblings: [String]
    /// 下级 / 派生标签。
    public var children: [String]
    /// 上级标签（pixpedia 的 parentTag），没有就是空串。
    public var parentTag: String
    /// 译名来自哪种语言：zh / zh_tw / en；没译名为空串。
    public var translationLang: String
    /// 该标签下的作品总数（网页搜索结果里的 total，取不到为 0）。
    public var workCount: Int

    public init(
        tag: String,
        abstract: String = "",
        coverUrl: String = "",
        hasPixpedia: Bool = false,
        translation: String = "",
        yomigana: String = "",
        romaji: String = "",
        description: String = "",
        siblings: [String] = [],
        children: [String] = [],
        parentTag: String = "",
        translationLang: String = "",
        workCount: Int = 0
    ) {
        self.tag = tag
        self.abstract = abstract
        self.coverUrl = coverUrl
        self.hasPixpedia = hasPixpedia
        self.translation = translation
        self.yomigana = yomigana
        self.romaji = romaji
        self.description = description
        self.siblings = siblings
        self.children = children
        self.parentTag = parentTag
        self.translationLang = translationLang
        self.workCount = workCount
    }
}

public enum TagInfoParsers {
    public static func parse(
        _ body: String,
        fallbackTag: String,
        locale: Locale = LanguageSettings.shared.resolvedLocale
    ) -> TagInfo? {
        guard let root = PixivParsers.parseObject(body),
              let b = root["body"] as? [String: Any] else { return nil }
        let rawTag = PixivParsers.stringOrEmpty(b, "tag").trimmingCharacters(in: .whitespacesAndNewlines)
        let tag = rawTag.isEmpty ? fallbackTag : rawTag
        let pixpedia = b["pixpedia"] as? [String: Any]
        let abstract = pixpedia.map { PixivParsers.stringOrEmpty($0, "abstract") } ?? ""
        let cover = pixpedia.map { PixivParsers.stringOrEmpty($0, "image") } ?? ""
        let siblings = stringList(pixpedia?["siblingsTags"])
        let children = stringList(pixpedia?["childrenTags"])
        let info = I18n.webLanguageInfo(locale)
        let description = parsePixpediaDescription(pixpedia?["description"] as? [String: Any], info: info)

        let names = (b["tagTranslation"] as? [String: Any])?[tag] as? [String: Any]
        let order: [String]
        if info.language == "ja" {
            order = ["ja", "zh_tw", "zh", "en"]
        } else if info.language == "zh" && info.traditional {
            order = ["zh_tw", "zh", "en"]
        } else if info.language == "zh" {
            order = ["zh", "zh_tw", "en"]
        } else {
            order = ["en", "zh", "zh_tw"]
        }
        var picked: (key: String, value: String)?
        for key in order {
            if let raw = names?[key] as? String {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    picked = (key, trimmed)
                    break
                }
            }
        }
        let translation = picked?.value ?? ""
        let translationLang = picked?.key ?? ""
        let romaji = names.map { PixivParsers.stringOrEmpty($0, "romaji") } ?? ""
        let yomigana = pixpedia.map { PixivParsers.stringOrEmpty($0, "yomigana") } ?? ""
        var parentTag = pixpedia.map { PixivParsers.stringOrEmpty($0, "parentTag") } ?? ""
        if parentTag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // 旧响应没有 parentTag 时，从面包屑里取当前标签的上一个
            if let trail = (b["breadcrumbs"] as? [String: Any])?["successor"] as? [Any] {
                let trailTags: [String] = trail.compactMap { el in
                    guard let obj = el as? [String: Any] else { return nil }
                    let name = PixivParsers.stringOrEmpty(obj, "tag")
                    return name.isEmpty ? nil : name
                }
                if let at = trailTags.firstIndex(of: tag), at > 0 {
                    parentTag = trailTags[at - 1]
                }
            }
        }
        let rich = !description.isEmpty || !siblings.isEmpty || !children.isEmpty
        let hasPixpedia = pixpedia != nil
            && (!abstract.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || rich)
        return TagInfo(
            tag: tag,
            abstract: abstract,
            coverUrl: cover,
            hasPixpedia: hasPixpedia,
            translation: translation,
            yomigana: yomigana,
            romaji: romaji,
            description: description,
            siblings: siblings,
            children: children,
            parentTag: parentTag == tag ? "" : parentTag,
            translationLang: translationLang
        )
    }

    private static func stringList(_ raw: Any?) -> [String] {
        guard let arr = raw as? [Any] else { return [] }
        return arr.compactMap { el in
            guard let s = el as? String else { return nil }
            return s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : s
        }
    }

    /// pixpedia 详述按界面语言挑一套，内容是一串 text / tag 片段，标签片段还原成 `#标签`。
    private static func parsePixpediaDescription(
        _ description: [String: Any]?,
        info: (language: String, traditional: Bool)
    ) -> String {
        guard let description else { return "" }
        let wanted: [String]
        if info.language == "ja" {
            wanted = ["ja"]
        } else if info.language == "zh" && info.traditional {
            wanted = ["zh_tw", "zh", "ja", "en"]
        } else if info.language == "zh" {
            wanted = ["zh", "zh_tw", "ja", "en"]
        } else {
            wanted = ["en", "ja"]
        }
        var parts: [Any]?
        for key in wanted {
            if let arr = description[key] as? [Any] {
                parts = arr
                break
            }
        }
        if parts == nil {
            parts = description.values.compactMap { $0 as? [Any] }.first
        }
        guard let parts else { return "" }
        var out = ""
        for element in parts {
            guard let obj = element as? [String: Any] else { continue }
            let content = PixivParsers.stringOrEmpty(obj, "content").trimmingCharacters(in: .whitespacesAndNewlines)
            if content.isEmpty { continue }
            if PixivParsers.stringOrEmpty(obj, "type") == "tag" {
                out += "#\(content)"
            } else {
                out += content
            }
        }
        out = out.replacingOccurrences(of: "\\s*\\n\\s*", with: "\n", options: .regularExpression)
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
