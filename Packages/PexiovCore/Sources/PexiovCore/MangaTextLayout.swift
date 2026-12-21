import Foundation

/// 漫画嵌字排版结果（对应原版 `MangaTextLayout.kt` 的 `MangaTextLayout`）。
public struct MangaTextLayout: Equatable, Sendable {
    public let lines: [String]
    public let size: Float

    public init(lines: [String], size: Float) {
        self.lines = lines
        self.size = size
    }
}

/// 极简的换行单元：宽度以 em 为单位。
private struct MangaWord {
    let value: String
    let width: Float
    let spaceBefore: Bool
}

/// 漫画译文排版引擎（移植自原版 `MangaTextLayout.kt`）：
/// 保留自然断点与禁则标点、均衡各行宽度、二分确定最大字号。
public enum MangaTextLayoutEngine {
    public static let em: Float = 100
    public static let pitch: Float = 1.22
    public static let maxChars = 512

    public static let openingCharacters = Set("（〔［｛〈《「『【〖〘〚([{‘“")
    public static let closingCharacters = Set("）〕］｝〉》」』】〗〙〛)]}’”。，、．！？：；,.!?:;…‥ー〜～・々ぁぃぅぇぉっゃゅょァィゥェォッャュョヵヶ")
    /// 竖排时需要旋转 90° 的标点与长音符。
    public static let turnCharacters = Set("（〔［｛〈《「『【〖〘〚([{）〕］｝〉》」』】〗〙〛)]}ー—–―〜～…‥：:＝=")
    /// 竖排时放在字框角落的标点。
    public static let cornerCharacters = Set("。、，．,.")

    /// 按字素拆分（对应 `String.splitMangaGlyphs`），保留代理对 / emoji 整体。
    public static func splitGlyphs(_ text: String) -> [String] {
        text.map(String.init)
    }

    private static func isCJK(_ glyph: Character) -> Bool {
        guard let scalar = glyph.unicodeScalars.first else { return false }
        let value = scalar.value
        return (0x2E80...0x9FFF).contains(value)
            || (0xAC00...0xD7AF).contains(value)
            || (0xF900...0xFAFF).contains(value)
            || (0xFF00...0xFFEF).contains(value)
            || (0x20000...0x2FA1F).contains(value)
    }

    /// 判断相邻字素之间是否允许自然换行：空白、CJK 逐字、开闭标点前后。
    private static func isNaturalBoundary(previous: String?, current: String) -> Bool {
        guard let previous, let prev = previous.first, let cur = current.first else { return true }
        if prev.isWhitespace || cur.isWhitespace { return true }
        if isCJK(prev) || isCJK(cur) { return true }
        if closingCharacters.contains(prev) || openingCharacters.contains(cur) { return true }
        return false
    }

    private static func isBlank(_ glyph: String) -> Bool {
        glyph.allSatisfy(\.isWhitespace)
    }

    private static func appendWord(
        _ words: inout [MangaWord],
        _ text: String,
        vertical: Bool,
        space: Bool,
        cells: Int,
        measure: (String) -> Float
    ) {
        if cells > 16 {
            // 没有自然断点的长串仍可按字素匀行，避免末行仅剩零头。
            for (index, glyph) in splitGlyphs(text).enumerated() {
                words.append(
                    MangaWord(
                        value: glyph,
                        width: vertical ? 1 : measure(glyph),
                        spaceBefore: index == 0 && space
                    )
                )
            }
        } else {
            words.append(
                MangaWord(
                    value: text,
                    width: vertical ? Float(cells) : measure(text),
                    spaceBefore: space
                )
            )
        }
    }

    /// 宽度以 em 为单位。先保留自然断点，再合并前后禁则标点，极长的连续串才强制分割。
    private static func mangaWords(
        _ text: String,
        vertical: Bool,
        measure: (String) -> Float
    ) -> [MangaWord] {
        var words: [MangaWord] = []
        var buffer = ""
        var cells = 0
        var space = false
        func flush() {
            guard !buffer.isEmpty else { return }
            appendWord(&words, buffer, vertical: vertical, space: space, cells: cells, measure: measure)
            buffer = ""
            cells = 0
            space = false
        }
        var gap = false
        var previousGlyph: String?
        for glyph in splitGlyphs(text) {
            if isBlank(glyph) {
                gap = true
            } else {
                let natural = gap || vertical || isNaturalBoundary(previous: previousGlyph, current: glyph)
                let allowed = !buffer.isEmpty
                    && !openingCharacters.contains(buffer.last!)
                    && !closingCharacters.contains(glyph.first!)
                if natural && allowed {
                    flush()
                    space = gap
                }
                buffer.append(glyph)
                cells += 1
                gap = false
            }
            previousGlyph = glyph
        }
        flush()
        return words
    }

    private static func truncated(_ text: String) -> String {
        guard text.utf16.count > maxChars else { return text }
        let prefixLength = maxChars - 1
        var units = Array(text.utf16.prefix(prefixLength))
        if let last = units.last, last >= 0xD800, last <= 0xDBFF {
            units.removeLast()
        }
        return String(decoding: units, as: UTF16.self) + "…"
    }

    public static func layout(
        text: String,
        vertical: Bool,
        along: Float,
        across: Float,
        maxSize: Float,
        measure: (String) -> Float
    ) -> MangaTextLayout? {
        guard along.isFinite, across.isFinite, maxSize.isFinite,
              min(along, across, maxSize) > 0 else { return nil }
        let limited = truncated(text)
        let content = vertical
            ? limited.replacingOccurrences(of: "“", with: "「").replacingOccurrences(of: "”", with: "」")
            : limited
        let paragraphs = content
            .split(whereSeparator: \.isNewline)
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { mangaWords($0, vertical: vertical, measure: measure) }
        if paragraphs.isEmpty { return nil }
        let space: Float = vertical ? 1 : measure(" ")

        // 贪心排版给出固定字号下的最少行数，二分确定最大可用字号。
        func fits(_ size: Float) -> Bool {
            let limit = along / size
            var count = paragraphs.count
            for words in paragraphs {
                var width: Float = 0
                for word in words {
                    if word.width > limit { return false }
                    let gap: Float = (width > 0 && word.spaceBefore) ? space : 0
                    if width + gap + word.width > limit {
                        count += 1
                        width = word.width
                    } else {
                        width += gap + word.width
                    }
                }
            }
            return (1 + Float(count - 1) * pitch) * size <= across
        }

        let widest = max(
            paragraphs.map { words in words.map(\.width).max() ?? 0 }.max() ?? 0,
            0.1
        )
        var high = min(maxSize, across, along / widest)
        var low: Float = 0
        for _ in 0..<16 {
            let size = low + (high - low) / 2
            if fits(size) {
                low = size
            } else {
                high = size
            }
        }
        guard low > 0 else { return nil }
        let lines = paragraphs.flatMap { balancedLines($0, limit: along / low, space: space) }
        return MangaTextLayout(lines: lines, size: low)
    }

    // 同样行数下最小化各行剩余宽度的平方，避免最后一行只剩一字。
    private static func balancedLines(_ words: [MangaWord], limit: Float, space: Float) -> [String] {
        let size = words.count
        var cost = [Double](repeating: .infinity, count: size + 1)
        var next = (0..<size).map { $0 + 1 }
        cost[size] = 0
        for start in stride(from: size - 1, through: 0, by: -1) {
            var width: Float = 0
            var end = start
            while end < size {
                if end > start && words[end].spaceBefore { width += space }
                width += words[end].width
                if width > limit { break }
                let slack = 1.0 - Double(width / limit)
                let score = cost[end + 1] + Double(size) + slack * slack
                if score <= cost[start] {
                    cost[start] = score
                    next[start] = end + 1
                }
                end += 1
            }
        }
        var lines: [String] = []
        var start = 0
        while start < size {
            let end = next[start]
            var line = ""
            for i in start..<end {
                let word = words[i]
                if i > start && word.spaceBefore { line.append(" ") }
                line.append(word.value)
            }
            lines.append(line)
            start = end
        }
        return lines
    }
}
