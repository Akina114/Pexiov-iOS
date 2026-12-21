import Foundation

/// 简介里的一段：普通文字或可点链接（`url` 为可打开的完整地址）。
public struct BioSegment: Equatable, Sendable {
    public let text: String
    public let url: String?

    public init(text: String, url: String? = nil) {
        self.text = text
        self.url = url
    }
}

/// 从画师简介里挑出链接（无 UI 依赖，可直接单测；对应原版 `BioLinks.kt`）。
/// 认三种写法：`https://…`、`http://…`、`www.…`；中文标点和成对括号不吞进链接。
public enum BioLinks {
    private static var pattern: Regex<AnyRegexOutput> {
        try! Regex(#"(?i)(https?://|www\.)[^\s<>"'“”「」『』（）【】\[\]{}，。、；：！？]+"#)
    }

    private static let trailing: Set<Character> = [
        ".", ",", ";", ":", "!", "?", "'", "\"", "…",
        "。", "，", "、", "；", "：", "！", "？",
        "」", "』", "】", "》", "〉", "]", "}", ">",
    ]

    public static func parse(_ raw: String) -> [BioSegment] {
        guard !raw.isEmpty else { return [] }
        var out: [BioSegment] = []
        var cursor = raw.startIndex
        for match in raw.matches(of: pattern) {
            let start = match.range.lowerBound
            var end = match.range.upperBound
            // 链接后面紧跟英文标点时去掉；末尾多出来的半括号也不属于链接
            while end > start, trailing.contains(raw[raw.index(before: end)]) {
                end = raw.index(before: end)
            }
            end = trimUnbalanced(raw, start: start, end: end)
            if end <= start { continue }
            let plain = String(raw[start..<end])
            if start > cursor {
                out.append(BioSegment(text: String(raw[cursor..<start])))
            }
            let lower = plain.lowercased()
            let url: String
            if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
                url = plain
            } else {
                url = "https://\(plain)"
            }
            out.append(BioSegment(text: plain, url: url))
            cursor = end
        }
        if cursor < raw.endIndex {
            out.append(BioSegment(text: String(raw[cursor...])))
        }
        return out
    }

    /// 末尾的 `)` 只有在链接里本身有对应的 `(` 时才保留。
    private static func trimUnbalanced(_ raw: String, start: String.Index, end: String.Index) -> String.Index {
        var stop = end
        while stop > start {
            let ch = raw[raw.index(before: stop)]
            if ch != ")" && ch != "）" { break }
            let open: Character = ch == ")" ? "(" : "（"
            var openCount = 0
            var closeCount = 0
            var i = start
            while i < stop {
                let c = raw[i]
                if c == open { openCount += 1 }
                if c == ch { closeCount += 1 }
                i = raw.index(after: i)
            }
            if closeCount > openCount {
                stop = raw.index(before: stop)
            } else {
                break
            }
        }
        return stop
    }
}
