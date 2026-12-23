import Testing
@testable import PexiovCore

@Suite struct NovelBlocksTests {

    @Test func buildParsesChapterPageBreakAndParagraphs() {
        let blocks = NovelBlocks.build(
            "[chapter:第一话 雨夜]\n　　「你好。」\n\n[newpage]\n第二段"
        )
        #expect(blocks.count == 4)
        #expect(blocks[0] == .chapter("第一话 雨夜"))
        guard case let .paragraph(first) = blocks[1] else {
            Issue.record("第二块应为段落")
            return
        }
        #expect(first.text == "「你好。」")
        #expect(first.first)
        #expect(first.leadingWhitespace == "\u{3000}\u{3000}")
        #expect(blocks[2] == .pageBreak)
        guard case let .paragraph(second) = blocks[3] else {
            Issue.record("第四块应为段落")
            return
        }
        #expect(second.text == "第二段")
        #expect(NovelBlocks.paragraphLines(blocks) == ["「你好。」", "第二段"])
    }

    @Test func buildParsesInlineMarkup() {
        let line = "[[rb:猫 > ねこ]]と｜犬《いぬ》　[b:粗体]　[i:斜体]　《《着》》　[jump:2]　[[jumpuri:链接 > https://example.com/a]]"
        let blocks = NovelBlocks.build(line)
        guard case let .paragraph(paragraph) = blocks.first else {
            Issue.record("应为段落")
            return
        }
        let spans = paragraph.spans
        #expect(spans.contains(.ruby(base: "猫", ruby: "ねこ")))
        #expect(spans.contains(.ruby(base: "犬", ruby: "いぬ")))
        #expect(spans.contains(.text("粗体", bold: true, italic: false)))
        #expect(spans.contains(.text("斜体", bold: false, italic: true)))
        #expect(spans.contains(.emphasis(text: "着", mark: NovelSpan.defaultEmphasisMark)))
        #expect(spans.contains(.jumpPage(2)))
        #expect(spans.contains(.jumpUri(label: "链接", url: "https://example.com/a")))
        #expect(!paragraph.text.contains("[["))
        #expect(!paragraph.text.contains("[b:"))
    }

    @Test func buildKeepsEmphasisMarkAndHandlesEmptyRuby() {
        let blocks = NovelBlocks.build("[[emphasismark:間 > 丶]]と[[rb:猫 > 猫]]と[[rb:猫 > ねこ]]")
        guard case let .paragraph(paragraph) = blocks.first else {
            Issue.record("应为段落")
            return
        }
        #expect(paragraph.spans.contains(.emphasis(text: "間", mark: "丶")))
        let rubies = paragraph.spans.compactMap { span -> (String, String)? in
            guard case let .ruby(base, ruby) = span else { return nil }
            return (base, ruby)
        }
        #expect(rubies.count == 1)
        #expect(rubies.first?.1 == "ねこ")
        #expect(paragraph.spans.contains(.text("猫", bold: false, italic: false)))
    }

    @Test func buildSplitsLongParagraphWithoutLosingSpans() {
        let long = String(repeating: "あ", count: 1200) + "[b:粗]" + String(repeating: "い", count: 900)
        let blocks = NovelBlocks.build(long, chunkSize: 1000)
        let paragraphs = blocks.compactMap { block -> NovelParagraph? in
            guard case let .paragraph(paragraph) = block else { return nil }
            return paragraph
        }
        #expect(paragraphs.count == 3)
        #expect(paragraphs.first?.first == true)
        #expect(paragraphs.dropFirst().allSatisfy { !$0.first })
        #expect(paragraphs.reduce(0) { $0 + $1.text.count } == 2101)
        #expect(paragraphs.flatMap(\.spans).contains(.text("粗", bold: true, italic: false)))
    }

    @Test func buildParsesImageMarkersBetweenText() {
        let blocks = NovelBlocks.build("前文[pixivimage:12345-2]后文\n[uploadedimage:999]")
        #expect(blocks.count == 4)
        guard case let .paragraph(first) = blocks[0] else {
            Issue.record("首块应为段落")
            return
        }
        #expect(first.text == "前文")
        #expect(blocks[1] == .image(NovelImage(imageId: "12345-2", pixivIllustId: "12345", pixivPage: 2)))
        guard case let .paragraph(tail) = blocks[2] else {
            Issue.record("第三块应为段落")
            return
        }
        #expect(tail.text == "后文")
        #expect(!tail.first)
        #expect(blocks[3] == .image(NovelImage(imageId: "999")))
    }

    @Test func detectsAuthorIndentationAndResolvesPrefix() {
        let authored = NovelBlocks.build("\u{3000}\u{3000}\u{3000}\u{3000}一行\n\u{3000}\u{3000}\u{3000}\u{3000}二行\n三行")
        #expect(NovelBlocks.hasExplicitAuthorIndentation(authored))
        let plain = NovelBlocks.build("一行\n二行\n三行")
        #expect(!NovelBlocks.hasExplicitAuthorIndentation(plain))

        guard case let .paragraph(first) = plain[0], case let .paragraph(second) = plain[1] else {
            Issue.record("应为段落")
            return
        }
        #expect(NovelBlocks.resolveIndentPrefix(first, indentSetting: true, hasExplicitAuthorIndent: false) == "\u{3000}\u{3000}")
        #expect(NovelBlocks.resolveIndentPrefix(second, indentSetting: true, hasExplicitAuthorIndent: false) == "\u{3000}\u{3000}")
        #expect(NovelBlocks.resolveIndentPrefix(first, indentSetting: false, hasExplicitAuthorIndent: false) == "")
        #expect(NovelBlocks.resolveIndentPrefix(first, indentSetting: true, hasExplicitAuthorIndent: true) == "")

        guard case let .paragraph(authoredFirst) = authored[0] else {
            Issue.record("应为段落")
            return
        }
        #expect(NovelBlocks.resolveIndentPrefix(authoredFirst, indentSetting: true, hasExplicitAuthorIndent: true) == "\u{3000}\u{3000}\u{3000}\u{3000}")
    }

    @Test func resolveChaptersPrefersExplicitAndFallsBackToPlainHeadings() {
        let explicit = NovelBlocks.build("[chapter:序]\n正文\n[chapter:后篇]\n尾")
        let chapters = NovelBlocks.resolveChapters(explicit, prologueLabel: "序章")
        #expect(chapters == [
            NovelChapterEntry(blockIndex: 0, title: "序"),
            NovelChapterEntry(blockIndex: 2, title: "后篇"),
        ])

        let plain = NovelBlocks.build("开场白\n第一章 起程\n正文\n第二章 归途\n正文")
        let fallback = NovelBlocks.resolveChapters(plain, prologueLabel: "序章")
        #expect(fallback == [
            NovelChapterEntry(blockIndex: 0, title: "序章", isPrologue: true),
            NovelChapterEntry(blockIndex: 1, title: "第一章 起程"),
            NovelChapterEntry(blockIndex: 3, title: "第二章 归途"),
        ])
        #expect(NovelBlocks.resolveChapters(plain, prologueLabel: "序章", plainHeadingFallback: false).isEmpty)

        let quoted = NovelBlocks.build("「第一章」这种是对话\n第一章 真标题\n正文")
        #expect(NovelBlocks.resolveChapters(quoted, prologueLabel: "序章") == [
            NovelChapterEntry(blockIndex: 0, title: "序章", isPrologue: true),
            NovelChapterEntry(blockIndex: 1, title: "第一章 真标题"),
        ])
        #expect(NovelBlocks.resolveChapters(NovelBlocks.build("只有正文"), prologueLabel: "序章").isEmpty)
    }

    @Test func recognizesBracketedChapterHeading() {
        let blocks = NovelBlocks.build("【第三章】可怕的发情期！\n正文第一段\n【第四章】\n正文第二段")
        let chapters = NovelBlocks.resolveChapters(blocks, prologueLabel: "序章")
        #expect(chapters.count == 2)
        #expect(chapters[0].title == "第三章 可怕的发情期！")
        #expect(chapters[1].title == "第四章")
    }

    @Test func readerStyleSanitizesOutOfRangeValues() {
        var style = ReaderStyle()
        style.fontSize = 99
        style.lineSpacing = 9
        style.weight = 600
        style.horizontalMargin = 1
        style.verticalMargin = 99
        style.paragraphSpacing = 99
        let clean = style.sanitized()
        #expect(clean.fontSize == ReaderStyle.maxFont)
        #expect(clean.lineSpacing == 2.6)
        #expect(clean.weight == 400)
        #expect(clean.horizontalMargin == ReaderStyle.minHorizontalMargin)
        #expect(clean.verticalMargin == ReaderStyle.maxVerticalMargin)
        #expect(clean.paragraphSpacing == 40)
    }

    @Test func sectionPageAndPlainText() {
        let blocks = NovelBlocks.build("第一节\n[newpage]\n第二节\n[chapter:标题]\n猫耳出现\n[newpage]\n第三节点")
        #expect(NovelBlocks.blockIndexForSectionPage(blocks, sectionPage: 1) == 0)
        #expect(NovelBlocks.blockIndexForSectionPage(blocks, sectionPage: 2) == 2)
        #expect(NovelBlocks.blockIndexForSectionPage(blocks, sectionPage: 3) == 6)
        #expect(NovelBlocks.blockIndexForSectionPage(blocks, sectionPage: 4) == nil)
        #expect(NovelBlocks.blockIndexForSectionPage(blocks, sectionPage: 0) == nil)

        let text = NovelBlocks.toPlainText(blocks)
        #expect(text.contains("标题"))
        #expect(text.contains("猫耳出现"))
        #expect(text.contains("---"))
        #expect(!text.contains("[newpage]"))
    }
}
