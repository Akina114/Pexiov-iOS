import Foundation

/// 搜索输入解析结果：默认关键词；以 `#`（或全角 `＃`）开头的词是标签，可多个标签 AND。
public struct SearchInput: Equatable, Sendable {
    public let keywords: [String]
    public let tags: [String]

    public var hasKeywords: Bool { !keywords.isEmpty }
    public var hasTags: Bool { !tags.isEmpty }
    public var isEmpty: Bool { keywords.isEmpty && tags.isEmpty }
    public var isKeywordOnly: Bool { hasKeywords && !hasTags }
    public var isTagOnly: Bool { hasTags && !hasKeywords }
    public var isMixed: Bool { hasKeywords && hasTags }

    /// 关键词部分，空格分隔（pixiv 多词 AND）。
    public var keywordWord: String { keywords.joined(separator: " ") }
    /// 标签部分，去掉 `#` 后空格分隔。
    public var tagWord: String { tags.joined(separator: " ") }
    /// 关键词与标签都保留的纯文本形式。
    public var word: String { (keywords + tags).joined(separator: " ") }
}

/// 搜索输入解析（对应 Android 原版 `data/SearchQuery.kt`）。
/// 示例：`猫 部屋` 关键词搜索；`#猫 #女の子` 两个标签同时满足；`猫 #女の子` 关键词 + 本地标签过滤。
public enum SearchQuery {

    public static func parse(_ raw: String) -> SearchInput {
        var keywords: [String] = []
        var tags: [String] = []
        var seenKeywords = Set<String>()
        var seenTags = Set<String>()
        for token in tokens(raw) {
            guard let first = token.first else { continue }
            if first == "#" || first == "＃" {
                let tag = String(token.drop(while: { $0 == "#" || $0 == "＃" }))
                if !tag.isEmpty, seenTags.insert(tag.lowercased()).inserted {
                    tags.append(tag)
                }
            } else if seenKeywords.insert(token.lowercased()).inserted {
                keywords.append(token)
            }
        }
        return SearchInput(keywords: keywords, tags: tags)
    }

    /// 把标签名转成搜索词里的标签写法（半角 `#`）；已经带 `#` / `＃` 的保留前缀。
    public static func tagToken(_ tag: String) -> String {
        let name = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return "" }
        if name.hasPrefix("#") || name.hasPrefix("＃") {
            let rest = String(name.drop(while: { $0 == "#" || $0 == "＃" }))
            return rest.isEmpty ? "" : "#\(rest)"
        }
        return "#\(name)"
    }

    private static func tokens(_ raw: String) -> [String] {
        var out: [String] = []
        var current = ""
        for ch in raw {
            if ch.isWhitespace {
                if !current.isEmpty {
                    out.append(current)
                    current = ""
                }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }
}
