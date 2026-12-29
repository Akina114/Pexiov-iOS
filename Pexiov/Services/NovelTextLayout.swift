import CoreText
import Foundation
import PexiovCore
import SwiftUI
import UIKit

/// 阅读器纸面配色：背景、墨色、次要文字、浮层底色。
struct NovelReaderPalette: Equatable {
    let background: UIColor
    let ink: UIColor
    let subtle: UIColor
    let chrome: UIColor
    let isDark: Bool

    static func resolve(paper: ReaderPaper, appDark: Bool) -> NovelReaderPalette {
        switch paper {
        case .paper:
            return NovelReaderPalette(
                background: UIColor(red: 0.988, green: 0.984, blue: 0.973, alpha: 1),
                ink: UIColor(white: 0.12, alpha: 1),
                subtle: UIColor(white: 0.12, alpha: 0.6),
                chrome: .white,
                isDark: false
            )
        case .ivory:
            return NovelReaderPalette(
                background: UIColor(red: 0.969, green: 0.949, blue: 0.906, alpha: 1),
                ink: UIColor(red: 0.165, green: 0.145, blue: 0.114, alpha: 1),
                subtle: UIColor(red: 0.165, green: 0.145, blue: 0.114, alpha: 0.6),
                chrome: UIColor(red: 1, green: 0.984, blue: 0.949, alpha: 1),
                isDark: false
            )
        case .sage:
            return NovelReaderPalette(
                background: UIColor(red: 0.906, green: 0.941, blue: 0.902, alpha: 1),
                ink: UIColor(red: 0.122, green: 0.176, blue: 0.129, alpha: 1),
                subtle: UIColor(red: 0.122, green: 0.176, blue: 0.129, alpha: 0.6),
                chrome: UIColor(red: 0.957, green: 0.984, blue: 0.953, alpha: 1),
                isDark: false
            )
        case .sepia:
            return NovelReaderPalette(
                background: UIColor(red: 0.933, green: 0.878, blue: 0.780, alpha: 1),
                ink: UIColor(red: 0.231, green: 0.180, blue: 0.118, alpha: 1),
                subtle: UIColor(red: 0.231, green: 0.180, blue: 0.118, alpha: 0.62),
                chrome: UIColor(red: 0.961, green: 0.929, blue: 0.871, alpha: 1),
                isDark: false
            )
        case .rose:
            return NovelReaderPalette(
                background: UIColor(red: 0.980, green: 0.925, blue: 0.937, alpha: 1),
                ink: UIColor(red: 0.239, green: 0.165, blue: 0.184, alpha: 1),
                subtle: UIColor(red: 0.239, green: 0.165, blue: 0.184, alpha: 0.6),
                chrome: UIColor(red: 1, green: 0.965, blue: 0.973, alpha: 1),
                isDark: false
            )
        case .sky:
            return NovelReaderPalette(
                background: UIColor(red: 0.914, green: 0.945, blue: 0.973, alpha: 1),
                ink: UIColor(red: 0.125, green: 0.188, blue: 0.251, alpha: 1),
                subtle: UIColor(red: 0.125, green: 0.188, blue: 0.251, alpha: 0.6),
                chrome: UIColor(red: 0.953, green: 0.976, blue: 0.996, alpha: 1),
                isDark: false
            )
        case .dark:
            return darkPalette
        case .midnight:
            return NovelReaderPalette(
                background: UIColor(red: 0.055, green: 0.082, blue: 0.122, alpha: 1),
                ink: UIColor(red: 0.843, green: 0.886, blue: 0.933, alpha: 1),
                subtle: UIColor(red: 0.843, green: 0.886, blue: 0.933, alpha: 0.62),
                chrome: UIColor(red: 0.102, green: 0.141, blue: 0.188, alpha: 1),
                isDark: true
            )
        case .amber:
            return NovelReaderPalette(
                background: UIColor(red: 0.129, green: 0.102, blue: 0.075, alpha: 1),
                ink: UIColor(red: 0.941, green: 0.878, blue: 0.776, alpha: 1),
                subtle: UIColor(red: 0.941, green: 0.878, blue: 0.776, alpha: 0.62),
                chrome: UIColor(red: 0.196, green: 0.153, blue: 0.110, alpha: 1),
                isDark: true
            )
        case .system:
            return appDark ? darkPalette : NovelReaderPalette(
                background: UIColor(red: 0.969, green: 0.961, blue: 0.941, alpha: 1),
                ink: UIColor(white: 0.137, alpha: 1),
                subtle: UIColor(white: 0.137, alpha: 0.6),
                chrome: .white,
                isDark: false
            )
        }
    }

    private static let darkPalette = NovelReaderPalette(
        background: UIColor(white: 0.043, alpha: 1),
        ink: UIColor(red: 0.910, green: 0.902, blue: 0.882, alpha: 1),
        subtle: UIColor(red: 0.910, green: 0.902, blue: 0.882, alpha: 0.6),
        chrome: UIColor(white: 0.11, alpha: 1),
        isDark: true
    )

    var swiftBackground: SwiftUI.Color { SwiftUI.Color(uiColor: background) }
    var swiftInk: SwiftUI.Color { SwiftUI.Color(uiColor: ink) }
    var swiftSubtle: SwiftUI.Color { SwiftUI.Color(uiColor: subtle) }
    var swiftChrome: SwiftUI.Color { SwiftUI.Color(uiColor: chrome) }
}

/// 分页后的一页：`range` 是当前 section 富文本里的字符范围。
struct NovelPage: Identifiable {
    let id: Int
    let sectionIndex: Int
    let range: NSRange
    let text: NSAttributedString
    let blockIndex: Int
    let paragraphIndex: Int?
    let paragraphOffset: Int
    let paragraphLength: Int
}

/// 阅读器排版结果：分页、目录页码、滚动模式的富文本与块范围。
struct NovelReaderLayout: @unchecked Sendable {
    let pages: [NovelPage]
    let chapterPages: [Int: Int]
    let paragraphPages: [Int: Int]
    let scrollText: NSAttributedString
    let scrollBlockRanges: [Int: NSRange]
    let scrollParagraphRanges: [Int: NSRange]
    let scrollParagraphBlocks: [Int: Int]
    /// 按字符位置升序预排，滚动时用二分查找定位段落，避免每次回调重新排序。
    let scrollParagraphOrder: [(location: Int, paragraph: Int)]

    static let empty = NovelReaderLayout(
        pages: [],
        chapterPages: [:],
        paragraphPages: [:],
        scrollText: NSAttributedString(string: ""),
        scrollBlockRanges: [:],
        scrollParagraphRanges: [:],
        scrollParagraphBlocks: [:],
        scrollParagraphOrder: []
    )
}

private struct NovelRenderSection {
    let index: Int
    let blockStart: Int
    let text: NSAttributedString
    let blockRanges: [Int: NSRange]
    let paragraphRanges: [Int: NSRange]
    let blockParagraphs: [Int: Int]
}

/// 把小说块排成 NSAttributedString，并按 CoreText 分页。纯展示层，不依赖 SwiftUI。
@MainActor
enum NovelTextLayout {

    private static let linkColor = UIColor(red: 0.231, green: 0.510, blue: 0.965, alpha: 1)
    private static var rubyImageCache: [String: UIImage] = [:]

    static func build(
        blocks: [NovelBlock],
        lines: [String],
        style: ReaderStyle,
        palette: NovelReaderPalette,
        title: String,
        author: String,
        size: CGSize,
        paged: Bool,
        images: [String: UIImage] = [:],
        bilingualLines: [String]? = nil
    ) -> NovelReaderLayout {
        guard !blocks.isEmpty else { return .empty }
        let imageMaxSize = CGSize(
            width: max(size.width, 120),
            height: paged ? max(size.height * 0.78, 140) : max(size.width * 1.5, 180)
        )
        var sections: [NovelRenderSection] = []
        if paged {
            sections = makeSections(
                blocks: blocks,
                lines: lines,
                style: style,
                palette: palette,
                title: title,
                author: author,
                images: images,
                bilingualLines: bilingualLines,
                imageMaxSize: imageMaxSize
            )
            guard !sections.isEmpty else { return .empty }
        }

        var pages: [NovelPage] = []
        var chapterPages: [Int: Int] = [:]
        var paragraphPages: [Int: Int] = [:]

        if paged, size.width > 1, size.height > 1 {
            for section in sections {
                let sectionPages = paginate(section: section, width: size.width, height: size.height)
                for page in sectionPages {
                    pages.append(NovelPage(
                        id: pages.count,
                        sectionIndex: section.index,
                        range: page.range,
                        text: page.text,
                        blockIndex: page.blockIndex,
                        paragraphIndex: page.paragraphIndex,
                        paragraphOffset: page.paragraphOffset,
                        paragraphLength: page.paragraphLength
                    ))
                }
            }
        }

        let scrollSection: NovelRenderSection? = paged ? nil : makeSections(
            blocks: blocks,
            lines: lines,
            style: style,
            palette: palette,
            title: title,
            author: author,
            singleSection: true,
            images: images,
            bilingualLines: bilingualLines,
            imageMaxSize: imageMaxSize
        ).first

        for section in sections {
            for (blockIndex, blockRange) in section.blockRanges {
                let page = pages.first { page in
                    page.sectionIndex == section.index &&
                        page.range.location <= blockRange.location &&
                        blockRange.location < page.range.location + max(page.range.length, 1)
                } ?? pages.first { page in
                    page.sectionIndex == section.index && page.range.location >= blockRange.location
                }
                if let page, chapterPages[blockIndex] == nil {
                    chapterPages[blockIndex] = page.id
                }
            }
        }

        if paged {
            for page in pages {
                if let paragraph = page.paragraphIndex, paragraphPages[paragraph] == nil {
                    paragraphPages[paragraph] = page.id
                }
            }
        }

        var scrollParagraphBlocks: [Int: Int] = [:]
        for (block, paragraph) in scrollSection?.blockParagraphs ?? [:] {
            scrollParagraphBlocks[paragraph] = block
        }
        let scrollParagraphOrder = (scrollSection?.paragraphRanges ?? [:])
            .map { (location: $0.value.location, paragraph: $0.key) }
            .sorted { $0.location < $1.location }

        return NovelReaderLayout(
            pages: pages,
            chapterPages: chapterPages,
            paragraphPages: paragraphPages,
            scrollText: scrollSection?.text ?? NSAttributedString(string: ""),
            scrollBlockRanges: scrollSection?.blockRanges ?? [:],
            scrollParagraphRanges: scrollSection?.paragraphRanges ?? [:],
            scrollParagraphBlocks: scrollParagraphBlocks,
            scrollParagraphOrder: scrollParagraphOrder
        )
    }

    // MARK: - 富文本

    private static func makeSections(
        blocks: [NovelBlock],
        lines: [String],
        style: ReaderStyle,
        palette: NovelReaderPalette,
        title: String,
        author: String,
        singleSection: Bool = false,
        images: [String: UIImage] = [:],
        bilingualLines: [String]? = nil,
        imageMaxSize: CGSize = CGSize(width: 300, height: 400)
    ) -> [NovelRenderSection] {
        var sections: [NovelRenderSection] = []
        var start = 0
        var paragraphStart = 0
        var sectionIndex = 0

        func appendSection(_ slice: ArraySlice<NovelBlock>, firstSection: Bool) {
            let built = renderSection(
                slice: slice,
                globalStart: slice.startIndex,
                paragraphStart: paragraphStart,
                sectionsIndex: sectionIndex,
                lines: lines,
                style: style,
                palette: palette,
                title: title,
                author: author,
                includeHeading: firstSection,
                includePageBreak: singleSection,
                images: images,
                bilingualLines: bilingualLines,
                imageMaxSize: imageMaxSize
            )
            if let built {
                sections.append(built)
                sectionIndex += 1
            }
        }

        if singleSection {
            let built = renderSection(
                slice: blocks[...],
                globalStart: 0,
                paragraphStart: 0,
                sectionsIndex: 0,
                lines: lines,
                style: style,
                palette: palette,
                title: title,
                author: author,
                includeHeading: true,
                includePageBreak: true,
                images: images,
                bilingualLines: bilingualLines,
                imageMaxSize: imageMaxSize
            )
            if let built { sections.append(built) }
            return sections
        }

        for (index, block) in blocks.enumerated() {
            if case .pageBreak = block {
                if start < index {
                    appendSection(blocks[start..<index], firstSection: sections.isEmpty)
                }
                paragraphStart += blocks[start..<index].reduce(into: 0) { count, item in
                    if case .paragraph = item { count += 1 }
                }
                start = index + 1
            }
        }
        if start < blocks.count {
            appendSection(blocks[start..<blocks.count], firstSection: sections.isEmpty)
        }
        return sections
    }

    private static func renderSection(
        slice: ArraySlice<NovelBlock>,
        globalStart: Int,
        paragraphStart: Int,
        sectionsIndex: Int,
        lines: [String],
        style: ReaderStyle,
        palette: NovelReaderPalette,
        title: String,
        author: String,
        includeHeading: Bool,
        includePageBreak: Bool,
        images: [String: UIImage] = [:],
        bilingualLines: [String]? = nil,
        imageMaxSize: CGSize = CGSize(width: 300, height: 400)
    ) -> NovelRenderSection? {
        let output = NSMutableAttributedString()
        var blockRanges: [Int: NSRange] = [:]
        var paragraphRanges: [Int: NSRange] = [:]
        var blockParagraphs: [Int: Int] = [:]
        let baseAttrs = attributes(style: style, palette: palette)
        let chapterAttrs = chapterAttributes(style: style, palette: palette)
        let headingAttrs = headingAttributes(style: style, palette: palette)
        let authorAttrs = authorAttributes(style: style, palette: palette)
        let noticeAttrs = noticeAttributes(style: style, palette: palette)
        let dividerAttrs = dividerAttributes(style: style, palette: palette)
        var bilingualAttrs = baseAttrs
        bilingualAttrs[.foregroundColor] = palette.ink.withAlphaComponent(0.80)
        let authorIndent = NovelBlocks.hasExplicitAuthorIndentation(Array(slice))
        var paragraphIndex = paragraphStart

        if includeHeading, !title.isEmpty {
            append(title, attrs: headingAttrs, to: output)
            if !author.isEmpty {
                output.append(NSAttributedString(string: "\n", attributes: headingAttrs))
                append(author, attrs: authorAttrs, to: output)
            }
            output.append(NSAttributedString(string: "\n", attributes: headingAttrs))
        }

        for (offset, block) in slice.enumerated() {
            let globalBlock = globalStart + offset
            switch block {
            case .pageBreak:
                if includePageBreak {
                    append("· · ·", attrs: dividerAttrs, to: output)
                    output.append(NSAttributedString(string: "\n", attributes: dividerAttrs))
                }
            case let .chapter(chapterTitle):
                let range = appendRange(chapterTitle, attrs: chapterAttrs, to: output)
                blockRanges[globalBlock] = range
                output.append(NSAttributedString(string: "\n", attributes: chapterAttrs))
            case let .paragraph(paragraph):
                let index = paragraphIndex
                paragraphIndex += 1
                blockParagraphs[globalBlock] = index
                let displayed = lines.indices.contains(index) ? lines[index] : paragraph.text
                let indent: String
                if displayed == paragraph.text {
                    indent = NovelBlocks.resolveIndentPrefix(
                        paragraph,
                        indentSetting: style.indent,
                        hasExplicitAuthorIndent: authorIndent
                    )
                } else if paragraph.first && style.indent && !authorIndent {
                    indent = "\u{3000}\u{3000}"
                } else {
                    indent = ""
                }
                let hasRuby = style.showRuby && paragraph.spans.contains { span in
                    switch span {
                    case .ruby, .emphasis: return true
                    default: return false
                    }
                }
                var paragraphAttrs = baseAttrs
                if hasRuby {
                    paragraphAttrs[.paragraphStyle] = paragraphStyle(
                        style: style,
                        extraLineHeight: ceil(CGFloat(style.fontSize) * 0.46 * 1.15 + 3)
                    )
                }
                let start = output.length
                if !indent.isEmpty {
                    append(indent, attrs: paragraphAttrs, to: output)
                }
                if displayed == paragraph.text {
                    appendSpans(paragraph.spans, style: style, palette: palette, baseAttrs: paragraphAttrs, to: output)
                } else {
                    append(displayed, attrs: baseAttrs, to: output)
                }
                output.append(NSAttributedString(string: "\n", attributes: paragraphAttrs))
                if let translated = bilingualLines.flatMap({ $0.indices.contains(index) ? $0[index] : nil })?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !translated.isEmpty, translated != displayed {
                    append(translated, attrs: bilingualAttrs, to: output)
                    output.append(NSAttributedString(string: "\n", attributes: paragraphAttrs))
                }
                let end = output.length
                paragraphRanges[index] = NSRange(location: start, length: max(0, end - start))
                blockRanges[globalBlock] = NSRange(location: start, length: max(0, end - start))
            case let .image(image):
                let start = output.length
                if let uiImage = images[image.imageId] ?? image.pixivIllustId.flatMap({ images[$0] }) {
                    let ratio = max(uiImage.size.width / max(uiImage.size.height, 1), 0.15)
                    var width = max(imageMaxSize.width, 40)
                    var height = width / ratio
                    if height > imageMaxSize.height {
                        height = imageMaxSize.height
                        width = height * ratio
                    }
                    let attachment = NSTextAttachment()
                    attachment.image = uiImage
                    attachment.bounds = CGRect(x: 0, y: 0, width: width, height: height)
                    let attachmentString = NSMutableAttributedString(attachment: attachment)
                    if let link = URL(string: "pexiov-image://\(image.imageId)") {
                        attachmentString.addAttribute(
                            .link,
                            value: link,
                            range: NSRange(location: 0, length: attachmentString.length)
                        )
                    }
                    output.append(attachmentString)
                } else {
                    append(image.label, attrs: noticeAttrs, to: output)
                }
                let end = output.length
                blockRanges[globalBlock] = NSRange(location: start, length: max(0, end - start))
                output.append(NSAttributedString(string: "\n", attributes: noticeAttrs))
            }
        }

        guard output.length > 0 else { return nil }
        return NovelRenderSection(
            index: sectionsIndex,
            blockStart: globalStart,
            text: output,
            blockRanges: blockRanges,
            paragraphRanges: paragraphRanges,
            blockParagraphs: blockParagraphs
        )
    }

    private static func append(_ text: String, attrs: [NSAttributedString.Key: Any], to output: NSMutableAttributedString) {
        output.append(NSAttributedString(string: text, attributes: attrs))
    }

    private static func appendRange(
        _ text: String,
        attrs: [NSAttributedString.Key: Any],
        to output: NSMutableAttributedString
    ) -> NSRange {
        let start = output.length
        output.append(NSAttributedString(string: text, attributes: attrs))
        return NSRange(location: start, length: (text as NSString).length)
    }

    private static func appendSpans(
        _ spans: [NovelSpan],
        style: ReaderStyle,
        palette: NovelReaderPalette,
        baseAttrs: [NSAttributedString.Key: Any],
        to output: NSMutableAttributedString
    ) {
        for span in spans {
            switch span {
            case let .text(text, bold, italic):
                var attrs = baseAttrs
                if bold || italic {
                    attrs[.font] = font(style: style, bold: bold, italic: italic)
                }
                append(text, attrs: attrs, to: output)
            case let .ruby(base, ruby):
                if style.showRuby {
                    appendRuby(base: base, ruby: ruby, attrs: baseAttrs, style: style, palette: palette, to: output)
                } else {
                    append(base, attrs: baseAttrs, to: output)
                }
            case let .emphasis(text, mark):
                if style.showRuby {
                    var index = text.startIndex
                    while index < text.endIndex {
                        let next = text.index(after: index)
                        let character = String(text[index..<next])
                        if character.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            append(character, attrs: baseAttrs, to: output)
                        } else {
                            appendRuby(
                                base: character,
                                ruby: mark,
                                attrs: baseAttrs,
                                style: style,
                                palette: palette,
                                to: output
                            )
                        }
                        index = next
                    }
                } else {
                    append(text, attrs: baseAttrs, to: output)
                }
            case let .jumpPage(page):
                var attrs = baseAttrs
                attrs[.link] = URL(string: "pexiov-jump:\(page)")
                attrs[.foregroundColor] = linkColor
                attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                append(L10n.novelJumpToSection(page), attrs: attrs, to: output)
            case let .jumpUri(label, url):
                var attrs = baseAttrs
                if let link = URL(string: url) {
                    attrs[.link] = link
                    attrs[.foregroundColor] = linkColor
                    attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                }
                append(label, attrs: attrs, to: output)
            }
        }
    }

    /// TextKit 不渲染 `CTRubyAnnotation`，用一张「注音在上、正文在下」的附件图实现，
    /// UITextView 与 CoreText 分页都能正确量到行高。
    private static func appendRuby(
        base: String,
        ruby: String,
        attrs: [NSAttributedString.Key: Any],
        style: ReaderStyle,
        palette: NovelReaderPalette,
        to output: NSMutableAttributedString
    ) {
        let baseFont = (attrs[.font] as? UIFont) ?? UIFont.systemFont(ofSize: CGFloat(style.fontSize))
        let baseColor = (attrs[.foregroundColor] as? UIColor) ?? palette.ink
        let rubyFont = UIFont.systemFont(ofSize: max(CGFloat(style.fontSize) * 0.46, 7), weight: .regular)
        let baseSize = (base as NSString).size(withAttributes: [.font: baseFont])
        let rubySize = (ruby as NSString).size(withAttributes: [.font: rubyFont])
        let width = max(1, ceil(max(baseSize.width, rubySize.width)) + 2)
        let baseHeight = max(1, ceil(baseFont.lineHeight))
        let rubyHeight = max(1, ceil(rubyFont.lineHeight))
        let height = baseHeight + rubyHeight
        let cacheKey = "\(base)|\(ruby)|\(baseFont.fontName)|\(baseFont.pointSize)|\(baseColor.description)|\(palette.subtle.description)"
        let image: UIImage
        if let cached = rubyImageCache[cacheKey] {
            image = cached
        } else {
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
            image = renderer.image { _ in
                (base as NSString).draw(
                    at: CGPoint(x: (width - baseSize.width) / 2, y: height - baseSize.height),
                    withAttributes: [.font: baseFont, .foregroundColor: baseColor]
                )
                (ruby as NSString).draw(
                    at: CGPoint(x: (width - rubySize.width) / 2, y: 0),
                    withAttributes: [.font: rubyFont, .foregroundColor: palette.subtle]
                )
            }
            if rubyImageCache.count > 800 { rubyImageCache.removeAll() }
            rubyImageCache[cacheKey] = image
        }
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = CGRect(x: 0, y: -baseFont.descender, width: width, height: height)
        output.append(NSAttributedString(attachment: attachment))
    }

    // MARK: - 属性

    private static func font(style: ReaderStyle, bold: Bool = false, italic: Bool = false) -> UIFont {
        let size = CGFloat(style.fontSize)
        let weight: UIFont.Weight
        switch style.weight {
        case 300: weight = .light
        case 500: weight = .medium
        case 700: weight = .bold
        default: weight = .regular
        }
        let base: UIFont
        switch style.font {
        case .system:
            base = UIFont.systemFont(ofSize: size, weight: weight)
        case .serif:
            let descriptor = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor
                .withDesign(.serif) ?? UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor
            base = UIFont(descriptor: descriptor, size: size)
        case .sans:
            base = UIFont(name: "HelveticaNeue", size: size)
                ?? UIFont.systemFont(ofSize: size, weight: weight)
        }
        var traits: UIFontDescriptor.SymbolicTraits = []
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        guard !traits.isEmpty else { return base }
        let descriptor = base.fontDescriptor.withSymbolicTraits(traits) ?? base.fontDescriptor
        return UIFont(descriptor: descriptor, size: size)
    }

    private static func paragraphStyle(
        style: ReaderStyle,
        fontSize: CGFloat? = nil,
        paragraphSpacing: CGFloat? = nil,
        extraLineHeight: CGFloat = 0
    ) -> NSParagraphStyle {
        let paragraph = NSMutableParagraphStyle()
        let size = fontSize ?? CGFloat(style.fontSize)
        let lineHeight = size * CGFloat(style.lineSpacing) + extraLineHeight
        paragraph.minimumLineHeight = lineHeight
        paragraph.maximumLineHeight = lineHeight
        paragraph.paragraphSpacing = paragraphSpacing ?? CGFloat(style.paragraphSpacing)
        paragraph.lineBreakMode = .byWordWrapping
        return paragraph
    }

    private static func attributes(style: ReaderStyle, palette: NovelReaderPalette) -> [NSAttributedString.Key: Any] {
        [
            .font: font(style: style),
            .foregroundColor: palette.ink,
            .paragraphStyle: paragraphStyle(style: style),
        ]
    }

    private static func chapterAttributes(style: ReaderStyle, palette: NovelReaderPalette) -> [NSAttributedString.Key: Any] {
        let size = CGFloat(style.fontSize + 4)
        let font = UIFont.systemFont(ofSize: size, weight: .bold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = size * 1.4
        paragraph.maximumLineHeight = size * 1.4
        paragraph.paragraphSpacing = CGFloat(style.paragraphSpacing + 6)
        paragraph.paragraphSpacingBefore = 10
        return [.font: font, .foregroundColor: palette.ink, .paragraphStyle: paragraph]
    }

    private static func headingAttributes(style: ReaderStyle, palette: NovelReaderPalette) -> [NSAttributedString.Key: Any] {
        let size = CGFloat(style.fontSize + 8)
        let font = UIFont.systemFont(ofSize: size, weight: .bold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = size * 1.3
        paragraph.maximumLineHeight = size * 1.3
        paragraph.paragraphSpacing = 8
        return [.font: font, .foregroundColor: palette.ink, .paragraphStyle: paragraph]
    }

    private static func authorAttributes(style: ReaderStyle, palette: NovelReaderPalette) -> [NSAttributedString.Key: Any] {
        [
            .font: UIFont.systemFont(ofSize: 13, weight: .regular),
            .foregroundColor: palette.subtle,
            .paragraphStyle: paragraphStyle(style: style, fontSize: 13, paragraphSpacing: 18),
        ]
    }

    private static func noticeAttributes(style: ReaderStyle, palette: NovelReaderPalette) -> [NSAttributedString.Key: Any] {
        [
            .font: UIFont.systemFont(ofSize: 12, weight: .regular),
            .foregroundColor: palette.subtle,
            .paragraphStyle: paragraphStyle(style: style, fontSize: 12, paragraphSpacing: CGFloat(style.paragraphSpacing)),
        ]
    }

    private static func dividerAttributes(style: ReaderStyle, palette: NovelReaderPalette) -> [NSAttributedString.Key: Any] {
        [
            .font: UIFont.systemFont(ofSize: 12, weight: .regular),
            .foregroundColor: palette.subtle,
            .paragraphStyle: paragraphStyle(style: style, fontSize: 12, paragraphSpacing: CGFloat(style.paragraphSpacing)),
        ]
    }

    // MARK: - 分页

    private struct RawPage {
        let range: NSRange
        let text: NSAttributedString
        let blockIndex: Int
        let paragraphIndex: Int?
        let paragraphOffset: Int
        let paragraphLength: Int
    }

    private static func paginate(section: NovelRenderSection, width: CGFloat, height: CGFloat) -> [RawPage] {
        let framesetter = CTFramesetterCreateWithAttributedString(section.text as CFAttributedString)
        let path = CGPath(rect: CGRect(x: 0, y: 0, width: width, height: height), transform: nil)
        var pages: [RawPage] = []
        var start = 0
        let length = section.text.length
        while start < length {
            let frame = CTFramesetterCreateFrame(
                framesetter,
                CFRange(location: start, length: 0),
                path,
                nil
            )
            let visible = CTFrameGetVisibleStringRange(frame)
            if visible.length <= 0 { break }
            var pageStart = max(start, visible.location)
            let pageEnd = min(length, visible.location + visible.length)
            if pageEnd <= pageStart { break }
            // 页首落在换行上时向前挪，避免整页第一行是空白。
            while pageStart < pageEnd {
                let char = (section.text.string as NSString).character(at: pageStart)
                if char == 10 || char == 13 {
                    pageStart += 1
                } else {
                    break
                }
            }
            if pageStart >= pageEnd { start = pageEnd; continue }
            let range = NSRange(location: pageStart, length: pageEnd - pageStart)
            let block = blockIndex(at: pageStart, in: section)
            let paragraph = paragraphIndex(at: pageStart, block: block, in: section)
            let paragraphRange = paragraph.flatMap { section.paragraphRanges[$0] }
            let paragraphOffset = paragraphRange.map {
                min(max(pageStart - $0.location, 0), max($0.length - 1, 0))
            } ?? 0
            let paragraphLength = max(paragraphRange?.length ?? 1, 1)
            pages.append(RawPage(
                range: range,
                text: section.text.attributedSubstring(from: range),
                blockIndex: block,
                paragraphIndex: paragraph,
                paragraphOffset: paragraphOffset,
                paragraphLength: paragraphLength
            ))
            start = pageEnd
        }
        return pages
    }

    private static func blockIndex(at location: Int, in section: NovelRenderSection) -> Int {
        let sorted = section.blockRanges.sorted { $0.value.location < $1.value.location }
        if let containing = sorted.last(where: { $0.value.location <= location }) {
            let end = containing.value.location + containing.value.length
            if location < end || containing.value.length == 0 { return containing.key }
        }
        if let next = sorted.first(where: { $0.value.location > location }) { return next.key }
        return section.blockStart
    }

    private static func paragraphIndex(at location: Int, block: Int, in section: NovelRenderSection) -> Int? {
        if let direct = section.blockParagraphs[block] { return direct }
        let sorted = section.blockParagraphs.sorted { $0.key < $1.key }
        return sorted.first(where: { $0.key >= block })?.value
    }
}
