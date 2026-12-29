import Foundation

/// 小说正文里的行内标记（pixiv 小说语法），阅读器按 span 渲染。
public enum NovelSpan: Hashable, Sendable {
    case text(String, bold: Bool, italic: Bool)
    /// `[[rb:汉字 > かんじ]]` 与 `｜汉字《かんじ》`。
    case ruby(base: String, ruby: String)
    /// `[[emphasismark:文字 > ﹅]]` 与 `《《文字》》`：每字上方叠一个着重号。
    case emphasis(text: String, mark: String)
    /// `[jump:2]`：跳到第 n 个 `[newpage]` 分节。
    case jumpPage(Int)
    /// `[[jumpuri:文字 > https://...]]`。
    case jumpUri(label: String, url: String)

    public static let defaultEmphasisMark = "﹅"

    public static func plain(_ text: String) -> NovelSpan {
        .text(text, bold: false, italic: false)
    }

    public static func emphasis(_ text: String) -> NovelSpan {
        .emphasis(text: text, mark: defaultEmphasisMark)
    }

    /// 译文、目录、纯文本导出使用的可读文字。
    public var plainText: String {
        switch self {
        case let .text(text, _, _): return text
        case let .ruby(base, ruby): return "\(base)（\(ruby)）"
        case let .emphasis(text, _): return text
        case .jumpPage: return ""
        case let .jumpUri(label, _): return label
        }
    }
}

/// 一段正文：超长段按 `NovelBlocks.build` 的 chunkSize 切开。
public struct NovelParagraph: Hashable, Sendable {
    public var text: String
    /// 这是原段落的开头（分块后的后续块为 false）。
    public var first: Bool
    /// 作者自己写的行首空白，按原样保留。
    public var leadingWhitespace: String
    public var spans: [NovelSpan]

    public init(
        text: String,
        first: Bool = true,
        leadingWhitespace: String = "",
        spans: [NovelSpan] = []
    ) {
        self.text = text
        self.first = first
        self.leadingWhitespace = leadingWhitespace
        self.spans = spans.isEmpty && !text.isEmpty ? [.plain(text)] : spans
    }
}

/// 插图标记：`[uploadedimage:ID]` / `[pixivimage:ID-PAGE]`。
public struct NovelImage: Hashable, Sendable {
    public var imageId: String
    public var pixivIllustId: String?
    public var pixivPage: Int

    public init(imageId: String, pixivIllustId: String? = nil, pixivPage: Int = 1) {
        self.imageId = imageId
        self.pixivIllustId = pixivIllustId
        self.pixivPage = pixivPage
    }

    /// 阅读器里的占位文案；图文排版接入真实图片前先保留 pixiv 作品号。
    public var label: String {
        if let pixivIllustId {
            return pixivPage > 1
                ? L10n.novelIllustrationPidPage(pixivIllustId, String(pixivPage))
                : L10n.novelIllustrationPid(pixivIllustId)
        }
        return L10n.novelIllustration
    }
}

/// 正文块：目录、分页、纯文本导出共用。
public enum NovelBlock: Hashable, Sendable {
    /// `[chapter:标题]`。
    case chapter(String)
    case paragraph(NovelParagraph)
    case image(NovelImage)
    /// `[newpage]` 分节符。
    case pageBreak
}

/// 目录条目：`blockIndex` 指向 `NovelBlock` 列表。
public struct NovelChapterEntry: Hashable, Sendable {
    public var blockIndex: Int
    public var title: String
    public var isPrologue: Bool

    public init(blockIndex: Int, title: String, isPrologue: Bool = false) {
        self.blockIndex = blockIndex
        self.title = title
        self.isPrologue = isPrologue
    }
}

/// pixiv 小说正文的纯逻辑解析（不依赖 UI），与 Android 原版 `NovelBlocks.kt` 对齐。
public enum NovelBlocks {

    private static let imageMarker = try! NSRegularExpression(
        pattern: #"\[(uploadedimage|pixivimage):(\d+)(?:-(\d+))?]"#
    )
    private static let chapterMarker = try! NSRegularExpression(pattern: #"^\[chapter:(.+)]$"#)
    private static let newPageMarker = try! NSRegularExpression(pattern: #"^\[newpage]$"#)

    private static let rubyMarker = try! NSRegularExpression(
        pattern: #"\[\[rb:([^>\r\n\]]+?)\s*>\s*([^\r\n\]]+?)]]"#
    )
    private static let emphasisMarker = try! NSRegularExpression(
        pattern: #"\[\[emphasismark:([^>\r\n\]]+?)(?:\s*>\s*([^>\r\n\]]+?))?]]"#
    )
    private static let jumpUriMarker = try! NSRegularExpression(
        pattern: #"\[\[jumpuri:([^>\r\n\]]+?)\s*>\s*(https?://[^\r\n\]]+?)]]"#,
        options: [.caseInsensitive]
    )
    private static let jumpPageMarker = try! NSRegularExpression(pattern: #"\[jump:(\d+)]"#)
    private static let boldMarker = try! NSRegularExpression(pattern: #"\[b:([^\r\n\]]+?)]"#)
    private static let italicMarker = try! NSRegularExpression(pattern: #"\[i:([^\r\n\]]+?)]"#)
    private static let shorthandEmphasisMarker = try! NSRegularExpression(pattern: #"《《([^\r\n《》]+?)》》"#)
    private static let shorthandRubyMarker = try! NSRegularExpression(
        pattern: #"[｜|]([^\r\n｜|《》]+?)《([^\r\n《》]+?)》"#
    )

    private static let plainChapterRegex = try! NSRegularExpression(
        pattern: #"^(?:第[零一二三四五六七八九十百千万〇两兩0-9]+[章节回話话巻卷集部节節幕](?:[\s　:：·\-—.】〕].*)?|(?:序章|序幕|序言|楔子|引子|终章|終章|尾声|尾聲|番外|后记|後記|あとがき|プロローグ|エピローグ)(?:[\s　:：·\-—.】〕].*)?|(?:Chapter|Ch\.?|Episode|Ep\.?|Part|Prologue|Epilogue)\s*\d*(?:[\s:：·\-—.].*)?)$"#,
        options: [.caseInsensitive]
    )

    private enum InlineKind: Int {
        case ruby = 0
        case emphasis = 1
        case jumpUri = 2
        case shorthandEmphasis = 3
        case shorthandRuby = 4
        case jumpPage = 5
        case bold = 6
        case italic = 7

        var priority: Int {
            switch self {
            case .ruby, .emphasis, .jumpUri: return 0
            case .shorthandEmphasis: return 1
            case .shorthandRuby: return 2
            case .jumpPage: return 3
            case .bold, .italic: return 4
            }
        }
    }

    /// 把正文拆成块。`chunkSize` 是超过多少字切段，详情页、阅读器与译文缓存共用同一份段落。
    public static func build(_ content: String, chunkSize: Int = 4000) -> [NovelBlock] {
        guard !content.isEmpty, chunkSize > 0 else { return [] }
        var blocks: [NovelBlock] = []
        for rawLine in content.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = String(rawLine)
            while line.hasSuffix("\r") { line.removeLast() }
            let leadingCount = countLeadingWhitespace(line)
            let leadingRaw = String(line.prefix(leadingCount))
            let body = String(line.dropFirst(leadingCount)).trimmingCharacters(in: .whitespaces)
            if body.isEmpty { continue }

            let nsBody = body as NSString
            let bodyRange = NSRange(location: 0, length: nsBody.length)
            if newPageMarker.firstMatch(in: body, range: bodyRange) != nil {
                blocks.append(.pageBreak)
                continue
            }
            if let match = chapterMarker.firstMatch(in: body, range: bodyRange) {
                let title = substring(body, match, 1).trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty { blocks.append(.chapter(title)) }
                continue
            }

            let leadingWhitespace = normalizeLeadingWhitespace(leadingRaw)
            let matches = imageMarker.matches(in: body, range: bodyRange)
            if matches.isEmpty {
                appendParagraph(
                    blocks: &blocks,
                    leadingWhitespace: leadingWhitespace,
                    spans: parseInlineSpans(body),
                    chunkSize: chunkSize
                )
                continue
            }

            var cursor = 0
            var usedLeading = false
            for match in matches {
                let start = match.range.location
                if start > cursor {
                    let before = substring(body, NSRange(location: cursor, length: start - cursor))
                        .trimmingCharacters(in: .whitespaces)
                    if !before.isEmpty {
                        let lead = usedLeading ? "" : leadingWhitespace
                        usedLeading = true
                        appendParagraph(
                            blocks: &blocks,
                            leadingWhitespace: lead,
                            spans: parseInlineSpans(before),
                            chunkSize: chunkSize
                        )
                    }
                }
                let kind = substring(body, match, 1)
                let targetId = substring(body, match, 2)
                let pageRaw = substring(body, match, 3)
                if kind == "pixivimage" {
                    let page = max(Int(pageRaw) ?? 1, 1)
                    let key = pageRaw.isEmpty ? targetId : "\(targetId)-\(page)"
                    blocks.append(.image(NovelImage(imageId: key, pixivIllustId: targetId, pixivPage: page)))
                } else {
                    blocks.append(.image(NovelImage(imageId: targetId)))
                }
                cursor = match.range.location + match.range.length
            }
            let bodyLength = (body as NSString).length
            if cursor < bodyLength {
                let tail = substring(body, NSRange(location: cursor, length: bodyLength - cursor))
                    .trimmingCharacters(in: .whitespaces)
                if !tail.isEmpty {
                    appendParagraph(
                        blocks: &blocks,
                        leadingWhitespace: usedLeading ? "" : leadingWhitespace,
                        spans: parseInlineSpans(tail),
                        chunkSize: chunkSize,
                        first: !usedLeading
                    )
                }
            }
        }
        return blocks
    }

    /// 正文段落文字列表：翻译、断点、目录查找都以这份为下标。
    public static func paragraphLines(_ blocks: [NovelBlock]) -> [String] {
        blocks.compactMap { block in
            guard case let .paragraph(paragraph) = block else { return nil }
            return paragraph.text
        }
    }

    /// 作者是否自己控制缩进（大量行首空白或长缩进），是的话阅读器不再自动加两个全角空格。
    public static func hasExplicitAuthorIndentation(_ blocks: [NovelBlock]) -> Bool {
        var totalFirst = 0
        var explicitFirst = 0
        var maxLeadingCols = 0
        for block in blocks {
            guard case let .paragraph(paragraph) = block, paragraph.first else { continue }
            totalFirst += 1
            guard !paragraph.leadingWhitespace.isEmpty else { continue }
            explicitFirst += 1
            let cols = paragraph.leadingWhitespace.reduce(0) { partial, character in
                switch character {
                case "\u{3000}": return partial + 2
                case "\t": return partial + 4
                default: return partial + 1
                }
            }
            maxLeadingCols = max(maxLeadingCols, cols)
        }
        guard explicitFirst > 0 else { return false }
        return maxLeadingCols >= 6 || (explicitFirst >= 3 && explicitFirst * 4 >= totalFirst)
    }

    /// 这一段要加的行首空白：作者写的优先，自动缩进只作用于段首且作者没自己缩进时。
    public static func resolveIndentPrefix(
        _ paragraph: NovelParagraph,
        indentSetting: Bool,
        hasExplicitAuthorIndent: Bool
    ) -> String {
        if !paragraph.leadingWhitespace.isEmpty { return paragraph.leadingWhitespace }
        if paragraph.first && indentSetting && !hasExplicitAuthorIndent { return "\u{3000}\u{3000}" }
        return ""
    }

    /// `[jump:N]` 的 N 是 1 起的 `[newpage]` 分节号，换算成块下标。
    public static func blockIndexForSectionPage(_ blocks: [NovelBlock], sectionPage: Int) -> Int? {
        guard sectionPage > 0, !blocks.isEmpty else { return nil }
        if sectionPage == 1 { return 0 }
        var breaks = 0
        for (index, block) in blocks.enumerated() {
            guard case .pageBreak = block else { continue }
            breaks += 1
            if breaks == sectionPage - 1 {
                let next = index + 1
                return next <= blocks.count - 1 ? next : index
            }
        }
        return nil
    }

    /// 目录：优先用 `[chapter:...]`；没有时把「第一章 …」这类独立短行当章节标题。
    public static func resolveChapters(
        _ blocks: [NovelBlock],
        prologueLabel: String,
        plainHeadingFallback: Bool = true
    ) -> [NovelChapterEntry] {
        guard !blocks.isEmpty else { return [] }
        var detected: [NovelChapterEntry] = []
        for (index, block) in blocks.enumerated() {
            guard case let .chapter(title) = block else { continue }
            detected.append(NovelChapterEntry(blockIndex: index, title: title))
        }
        if detected.isEmpty, plainHeadingFallback {
            for (index, block) in blocks.enumerated() {
                guard case let .paragraph(paragraph) = block, paragraph.first else { continue }
                let candidate = paragraph.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if isPlainChapterHeading(candidate) {
                    detected.append(NovelChapterEntry(blockIndex: index, title: displayChapterTitle(candidate)))
                }
            }
        }
        guard let first = detected.first else { return [] }
        let hasSubstantiveBefore = blocks[..<first.blockIndex].contains { block in
            switch block {
            case let .paragraph(paragraph):
                return paragraph.text.contains { !$0.isWhitespace }
            case .image:
                return true
            case .chapter, .pageBreak:
                return false
            }
        }
        if hasSubstantiveBefore {
            return [NovelChapterEntry(blockIndex: 0, title: prologueLabel, isPrologue: true)] + detected
        }
        return detected
    }

    /// 导出纯文本：保留章节与段落，标记丢掉。
    public static func toPlainText(_ blocks: [NovelBlock]) -> String {
        var out = ""
        for block in blocks {
            switch block {
            case let .chapter(title):
                out += title + "\n\n"
            case let .paragraph(paragraph):
                out += paragraph.leadingWhitespace + paragraph.text + "\n\n"
            case .pageBreak:
                out += "---\n\n"
            case .image:
                break
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 行内标记

    static func parseInlineSpans(_ segment: String) -> [NovelSpan] {
        guard !segment.isEmpty else { return [] }
        guard mayContainInlineMarkup(segment) else { return [.plain(segment)] }
        let hasDoubleBracket = segment.contains("[[")
        let hasSingleBracket = segment.contains("[")
        let hasShorthandRuby = segment.contains("《") && (segment.contains("｜") || segment.contains("|"))
        let hasShorthandEmphasis = segment.contains("《《")
        var spans: [NovelSpan] = []
        var cursor = segment.startIndex
        while cursor < segment.endIndex {
            let searchRange = NSRange(cursor..<segment.endIndex, in: segment)
            var bestKind: InlineKind?
            var bestMatch: NSTextCheckingResult?

            func consider(_ kind: InlineKind, _ regex: NSRegularExpression) {
                guard let match = regex.firstMatch(in: segment, range: searchRange) else { return }
                if let current = bestMatch {
                    if match.range.location < current.range.location ||
                        (match.range.location == current.range.location && kind.priority < (bestKind?.priority ?? .max)) {
                        bestKind = kind
                        bestMatch = match
                    }
                } else {
                    bestKind = kind
                    bestMatch = match
                }
            }

            if hasDoubleBracket {
                consider(.ruby, rubyMarker)
                consider(.emphasis, emphasisMarker)
                consider(.jumpUri, jumpUriMarker)
            }
            if hasShorthandEmphasis { consider(.shorthandEmphasis, shorthandEmphasisMarker) }
            if hasShorthandRuby { consider(.shorthandRuby, shorthandRubyMarker) }
            if hasSingleBracket {
                consider(.jumpPage, jumpPageMarker)
                consider(.bold, boldMarker)
                consider(.italic, italicMarker)
            }

            guard let kind = bestKind, let match = bestMatch else {
                spans.append(.plain(String(segment[cursor...])))
                break
            }
            guard let matchRange = Range(match.range, in: segment) else { break }
            if cursor < matchRange.lowerBound {
                spans.append(.plain(String(segment[cursor..<matchRange.lowerBound])))
            }
            switch kind {
            case .ruby, .shorthandRuby:
                let base = substring(segment, match, 1).trimmingCharacters(in: .whitespaces)
                let ruby = substring(segment, match, 2).trimmingCharacters(in: .whitespaces)
                if ruby.isEmpty || ruby == base {
                    if !base.isEmpty { spans.append(.plain(base)) }
                } else {
                    spans.append(.ruby(base: base, ruby: ruby))
                }
            case .emphasis:
                let body = substring(segment, match, 1)
                let rawMark = substring(segment, match, 2).trimmingCharacters(in: .whitespaces)
                let mark = rawMark.isEmpty ? NovelSpan.defaultEmphasisMark : String(rawMark.prefix(1))
                if !body.isEmpty { spans.append(.emphasis(text: body, mark: mark)) }
            case .shorthandEmphasis:
                let body = substring(segment, match, 1)
                if !body.isEmpty { spans.append(.emphasis(body)) }
            case .jumpUri:
                let label = substring(segment, match, 1).trimmingCharacters(in: .whitespaces)
                let url = substring(segment, match, 2).trimmingCharacters(in: .whitespaces)
                if !label.isEmpty { spans.append(.jumpUri(label: label, url: url)) }
            case .jumpPage:
                let raw = substring(segment, match, 1)
                if let page = Int(raw), page > 0 {
                    spans.append(.jumpPage(page))
                } else {
                    spans.append(.plain(String(segment[matchRange])))
                }
            case .bold:
                let body = substring(segment, match, 1)
                if !body.isEmpty { spans.append(.text(body, bold: true, italic: false)) }
            case .italic:
                let body = substring(segment, match, 1)
                if !body.isEmpty { spans.append(.text(body, bold: false, italic: true)) }
            }
            cursor = matchRange.upperBound
        }
        return spans
    }

    private static func appendParagraph(
        blocks: inout [NovelBlock],
        leadingWhitespace: String,
        spans: [NovelSpan],
        chunkSize: Int,
        first: Bool = true
    ) {
        guard !spans.isEmpty else { return }
        let fullPlain = spansPlainText(spans)
        guard !fullPlain.isEmpty else { return }
        if fullPlain.count <= chunkSize {
            blocks.append(.paragraph(NovelParagraph(
                text: fullPlain,
                first: first,
                leadingWhitespace: leadingWhitespace,
                spans: spans
            )))
            return
        }

        var currentSpans: [NovelSpan] = []
        var currentLength = 0
        var isFirst = first

        func flush() {
            guard !currentSpans.isEmpty else { return }
            let plain = spansPlainText(currentSpans)
            if !plain.isEmpty {
                blocks.append(.paragraph(NovelParagraph(
                    text: plain,
                    first: isFirst,
                    leadingWhitespace: isFirst ? leadingWhitespace : "",
                    spans: currentSpans
                )))
                isFirst = false
            }
            currentSpans = []
            currentLength = 0
        }

        for span in spans {
            switch span {
            case let .text(text, bold, italic):
                var offset = text.startIndex
                while offset < text.endIndex {
                    let room = max(chunkSize - currentLength, 1)
                    let end = text.index(offset, offsetBy: room, limitedBy: text.endIndex) ?? text.endIndex
                    let piece = String(text[offset..<end])
                    currentSpans.append(.text(piece, bold: bold, italic: italic))
                    currentLength += piece.count
                    offset = end
                    if currentLength >= chunkSize { flush() }
                }
            default:
                let length = spanPlainLength(span)
                if currentLength > 0, currentLength + length > chunkSize { flush() }
                currentSpans.append(span)
                currentLength += length
                if currentLength >= chunkSize { flush() }
            }
        }
        flush()
    }

    private static func spanPlainLength(_ span: NovelSpan) -> Int {
        switch span {
        case let .text(text, _, _): return text.count
        case let .ruby(base, _): return base.count
        case let .emphasis(text, _): return text.count
        case .jumpPage: return 4
        case let .jumpUri(label, _): return label.count
        }
    }

    private static func spansPlainText(_ spans: [NovelSpan]) -> String {
        spans.map(\.plainText).joined()
    }

    private static func mayContainInlineMarkup(_ segment: String) -> Bool {
        segment.contains("[") || segment.contains("｜") || segment.contains("|") || segment.contains("《")
    }

    private static func countLeadingWhitespace(_ line: String) -> Int {
        var count = 0
        for character in line {
            guard character == " " || character == "\u{3000}" || character == "\t" else { break }
            count += 1
        }
        return count
    }

    private static func normalizeLeadingWhitespace(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\t", with: "\u{3000}\u{3000}")
    }

    private static func substring(_ source: String, _ match: NSTextCheckingResult, _ index: Int) -> String {
        guard index < match.numberOfRanges else { return "" }
        let range = match.range(at: index)
        guard range.location != NSNotFound, let swiftRange = Range(range, in: source) else { return "" }
        return String(source[swiftRange])
    }

    private static func substring(_ source: String, _ range: NSRange) -> String {
        guard let swiftRange = Range(range, in: source) else { return "" }
        return String(source[swiftRange])
    }

    private static func displayChapterTitle(_ raw: String) -> String {
        var title = raw
        if let first = title.first, "【〔".contains(first) {
            title.removeFirst()
        }
        if let close = title.firstIndex(where: { $0 == "】" || $0 == "〕" }) {
            let prefix = title[..<close]
            let suffix = title[title.index(after: close)...].trimmingCharacters(in: .whitespaces)
            title = suffix.isEmpty ? String(prefix) : "\(prefix) \(suffix)"
        }
        return title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isPlainChapterHeading(_ trimmed: String) -> Bool {
        guard !trimmed.isEmpty else { return false }
        var candidate = trimmed
        if let first = candidate.first, "【〔".contains(first) {
            candidate.removeFirst()
        }
        guard !candidate.isEmpty, candidate.count <= 42 else { return false }
        if let first = candidate.first, "「『“\"".contains(first) { return false }
        if candidate.contains("。") { return false }
        let range = NSRange(location: 0, length: (candidate as NSString).length)
        return plainChapterRegex.firstMatch(in: candidate, range: range) != nil
    }
}
