import Foundation

/// 标签联想候选（`v2/search/autocomplete` 或本地标签兜底）。
public struct SuggestedTag: Hashable, Sendable {
    public let name: String
    public let translation: String

    public init(name: String, translation: String = "") {
        self.name = name
        self.translation = translation
    }
}

/// 搜索框最后一个词的标签联想解析（对应 Android 原版 `TagCompletion`）。
public enum TagCompletion {

    /// 当前光标所在词的起始位置（跳过行首/词首的 `-` 与 `#` / `＃` 前缀）。
    private static func startIndex(in query: String) -> String.Index {
        var idx = query.startIndex
        if let lastSpace = query.lastIndex(where: { $0.isWhitespace }) {
            idx = query.index(after: lastSpace)
        }
        if idx < query.endIndex, query[idx] == "-" {
            idx = query.index(after: idx)
        }
        while idx < query.endIndex, query[idx] == "#" || query[idx] == "＃" {
            idx = query.index(after: idx)
        }
        return idx
    }

    public static func lastWord(_ query: String) -> String {
        let word = String(query[startIndex(in: query)...])
        if word.count > 100 || (!word.isEmpty && word.allSatisfy({ $0.isNumber })) {
            return ""
        }
        return word
    }

    public static func replaceLast(_ query: String, name: String) -> String {
        String(query[..<startIndex(in: query)]) + name
    }

    /// 联想词都是标签：填入时自动写成 `#标签`，已有 `#` 前缀就不再重复加。
    public static func replaceLastTag(_ query: String, name: String) -> String {
        let prefix = String(query[..<startIndex(in: query)])
        let hasHash = prefix.hasSuffix("#") || prefix.hasSuffix("＃")
        return prefix + (hasHash ? name : SearchQuery.tagToken(name))
    }

    /// 解析 `{ "tags": [{ "name", "translated_name" }] }`。
    public static func parse(_ body: String) -> [SuggestedTag] {
        guard let data = body.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tags = root["tags"] as? [Any] else { return [] }
        var seen = Set<String>()
        var out: [SuggestedTag] = []
        for item in tags {
            guard let obj = item as? [String: Any] else { continue }
            let name = (obj["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let rawTranslation = (obj["translated_name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let translation = rawTranslation.caseInsensitiveCompare(name) == .orderedSame ? "" : rawTranslation
            guard seen.insert(name.lowercased()).inserted else { continue }
            out.append(SuggestedTag(name: name, translation: translation))
        }
        return out
    }

    /// 本地标签候选：按包含关系匹配并去重。
    public static func local(_ word: String, names: [String]) -> [SuggestedTag] {
        var seen = Set<String>()
        var out: [SuggestedTag] = []
        for raw in names {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            guard name.range(of: word, options: [.caseInsensitive]) != nil else { continue }
            guard seen.insert(name.lowercased()).inserted else { continue }
            out.append(SuggestedTag(name: name))
        }
        return out
    }
}
