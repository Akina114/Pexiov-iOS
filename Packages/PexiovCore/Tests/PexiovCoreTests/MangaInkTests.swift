import Foundation
import Testing
@testable import PexiovCore

@Suite struct MangaInkTests {

    // MARK: - Helpers

    private func fill(_ pixels: inout [UInt32], _ width: Int, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: UInt32) {
        for row in y..<(y + h) {
            let start = row * width + x
            for i in start..<(start + w) {
                pixels[i] = color
            }
        }
    }

    // MARK: - Color bubbles (MangaColorTest)

    private let paper: UInt32 = 0xFF96_95B7
    private let halo: UInt32 = 0xFFFF_FFFF
    private let ink: UInt32 = 0xFF00_0000

    /// 彩稿气泡：深色面板里的淡紫气泡，白描边连成一片包着黑字。
    private func coloredPage() -> [UInt32] {
        let width = 400
        var page = [UInt32](repeating: 0xFF1D_152C, count: width * width)
        fill(&page, width, 40, 40, 320, 320, paper)
        fill(&page, width, 110, 90, 180, 220, halo)
        // 3 列竖排黑字，占描边块约一成
        for col in 0...2 {
            let x = 126 + col * 54
            for row in 0...4 {
                let y = 110 + row * 38
                fill(&page, width, x, y, 26, 5, ink)
                fill(&page, width, x + 10, y, 5, 26, ink)
                fill(&page, width, x, y + 21, 26, 5, ink)
                fill(&page, width, x, y, 5, 26, ink)
            }
        }
        return page
    }

    @Test func tintedBubbleWithWhiteHaloErasesTextToPaper() throws {
        let w = 400
        let page = coloredPage()
        let box = MangaBox(left: 300, top: 250, right: 700, bottom: 750)
        var output = page
        let inkTool = try #require(MangaInk(pixels: page, width: w, height: w))
        let patch = try #require(inkTool.clean(MangaBubble(box: box, text: "测试译文", vertical: true), into: &output))
        #expect(patch.ink == ink)
        #expect(patch.paper == paper || patch.paper == halo)
        // 框里的黑字已擦掉，面板与气泡外框保持原样
        var foundInk = false
        for y in 100..<300 {
            for x in 120..<280 where output[y * w + x] == ink {
                foundInk = true
                break
            }
            if foundInk { break }
        }
        #expect(!foundInk)
        #expect(output[0] == page[0])
        #expect(output[60 * w + 60] == paper)
        // 原数组不被改动
        #expect(page[100 * w + 150] == halo)
    }

    @Test func darkPanelOutsideBubbleIsNeverTreatedAsPaper() throws {
        let w = 400
        let page = coloredPage()
        var output = page
        let inkTool = try #require(MangaInk(pixels: page, width: w, height: w))
        let patch = inkTool.clean(MangaBubble(box: MangaBox(left: 0, top: 0, right: 250, bottom: 250), text: "x", vertical: true), into: &output)
        #expect(patch == nil)
        #expect(output == page)
    }

    // MARK: - Align (MangaColorTest)

    @Test func alignSnapsEachOffsetBubbleToItsOwnHint() {
        let first = MangaBox(left: 100, top: 100, right: 200, bottom: 300)
        let second = MangaBox(left: 500, top: 120, right: 600, bottom: 320)
        let a = MangaBubble(box: MangaBox(left: 108, top: 108, right: 204, bottom: 296), text: "第一句", vertical: true)
        let b = MangaBubble(box: MangaBox(left: 506, top: 126, right: 604, bottom: 314), text: "第二句", vertical: true)
        let aligned = MangaLettering.align([a, b], hints: [first, second])
        #expect(aligned.map(\.box) == [first, second])
        #expect(aligned.map(\.text) == ["第一句", "第二句"])
    }

    @Test func alignLeavesUnmatchedBubbleInPlace() {
        let hint = MangaBox(left: 100, top: 100, right: 200, bottom: 300)
        let near = MangaBubble(box: MangaBox(left: 104, top: 104, right: 202, bottom: 298), text: "贴着的", vertical: true)
        let far = MangaBubble(box: MangaBox(left: 600, top: 100, right: 680, bottom: 300), text: "无关的", vertical: true)
        let aligned = MangaLettering.align([near, far], hints: [hint])
        #expect(aligned.map(\.box) == [hint, far.box])
        // 没有可对齐的字迹时原样返回
        #expect(MangaLettering.align([far], hints: [hint]) == [far])
        #expect(MangaLettering.align([near], hints: []) == [near])
    }

    @Test func alignPairsOneHintToOneBubbleWhenBoxesCompete() {
        let hint = MangaBox(left: 100, top: 100, right: 200, bottom: 300)
        let closer = MangaBubble(box: MangaBox(left: 104, top: 104, right: 202, bottom: 298), text: "更近的", vertical: true)
        let looser = MangaBubble(box: MangaBox(left: 180, top: 104, right: 300, bottom: 298), text: "偏一点的", vertical: true)
        let aligned = MangaLettering.align([looser, closer], hints: [hint])
        #expect(aligned[1].box == hint)
        #expect(aligned[0].box == looser.box)
    }

    // MARK: - Repair / split combined (MangaRepairTest)

    @Test func partialResultsKeepSafeRowsAndResolveIds() throws {
        let first = MangaBox(left: 291, top: 166, right: 343, bottom: 283)
        let second = MangaBox(left: 159, top: 254, right: 275, bottom: 371)
        let hints = [first, second]
        let a = MangaBubble(box: first, text: "先绕城示众，", vertical: true)
        let b = MangaBubble(box: second, text: "然后再处刑。", vertical: true)
        let raw = """
        [{"id":1,"text":"先绕城示众，"},null,{"box":[0,0,1000,1000],"text":"x"},
         {"id":2,"dir":"v","text":"然后再处刑。"},{"box":[0,0,-1,50],"text":"bad"},
         {"id":22,"text":"invalid"},{"id":1,"text":"重复"},{"id":2,"text":""}]
        """
        #expect(try MangaLettering.decode(raw: raw, hints: hints) == [a, b])
        #expect(throws: TranslationFailure.self) { _ = try MangaLettering.decode(raw: raw) }
    }

    @Test func splitCachedCombinedBoxPreservesPunctuationAndOrder() {
        let first = MangaBox(left: 291, top: 166, right: 343, bottom: 283)
        let second = MangaBox(left: 159, top: 254, right: 275, bottom: 371)
        let hints = [first, second]
        let a = MangaBubble(box: first, text: "先绕城示众，", vertical: true)
        let b = MangaBubble(box: second, text: "然后再处刑。", vertical: true)
        var combined = a
        combined.box = MangaBox(left: 159, top: 166, right: 380, bottom: 397)
        combined.text = a.text + b.text
        #expect(MangaLettering.splitCombined(combined, hints: hints.reversed()) == [a, b])
        #expect(MangaLettering.splitCombined(a, hints: hints).isEmpty)
    }

    @Test func supplementNeverReplacesSuccessfulText() {
        let first = MangaBox(left: 291, top: 166, right: 343, bottom: 283)
        let second = MangaBox(left: 159, top: 254, right: 275, bottom: 371)
        let a = MangaBubble(box: first, text: "先绕城示众，", vertical: true)
        let b = MangaBubble(box: second, text: "然后再处刑。", vertical: true)
        var replaced = a
        replaced.text = "不应替换"
        let additions = [replaced, b, b]
        #expect(MangaLettering.merge([a], additions) == [a, b])
        #expect(MangaLettering.merge([a], []) == [a])
    }

    @Test func offsetColumnsInOneBalloonSplitWithoutErasingOutline() throws {
        let width = 600
        var pixels = [UInt32](repeating: 0xFF55_5555, count: width * 600)
        fill(&pixels, width, 80, 120, 110, 108, 0xFFFF_FFFF)
        fill(&pixels, width, 144, 60, 86, 102, 0xFFFF_FFFF)
        let expected = pixels
        for x in [100, 115, 130, 145, 167, 182] {
            for i in 0...5 {
                let y = (x <= 145 ? 133 : 79) + i * 13
                fill(&pixels, width, x, y, 10, 3, 0xFF00_0000)
                fill(&pixels, width, x + 4, y, 2, 10, 0xFF00_0000)
            }
        }
        let inkTool = try #require(MangaInk(pixels: pixels, width: width, height: 600))
        let boxes = inkTool.hints()
        #expect(boxes.count == 2)
        #expect(!boxes[0].conflicts(boxes[1]))
        let rows = boxes.map { MangaBubble(box: $0, text: "先绕城示众，", vertical: true) }
        let missing = inkTool.plan(Array(rows.prefix(1)))
        #expect(missing.gaps == [boxes.last!])
        #expect(missing.incomplete)
        let complete = inkTool.plan(rows)
        #expect(!complete.incomplete)
        var output = pixels
        for bubble in complete.placed {
            _ = inkTool.clean(bubble, into: &output)
        }
        #expect(output == expected)
    }

    // MARK: - Reverse ink (MangaReverseInkTest)

    private let reverseWidth = 600
    private let black: UInt32 = 0xFF00_0000

    private func reverseTexture() -> [UInt32] {
        let w = reverseWidth
        var pixels = [UInt32](repeating: 0, count: w * w)
        for p in 0..<(w * w) {
            let x = p % w
            let y = p / w
            if x == 145 || x == 210 || x + y == 266 {
                pixels[p] = black
            } else if (x + y) % 3 == 0 {
                pixels[p] = 0xFF56_5656
            } else {
                pixels[p] = 0xFF29_2929
            }
        }
        return pixels
    }

    private func drawReverseText(_ page: inout [UInt32], left: Int, top: Int, horizontal: Bool = false) {
        let w = reverseWidth
        for i in 0...5 {
            for j in 0...1 {
                let x = left + (horizontal ? 11 * i : 14 * j)
                let y = top + (horizontal ? 14 * j : 11 * i)
                for v in 0...8 {
                    for u in 0...8 where v == 1 || v == 6 || u == 4 {
                        page[(y + v) * w + x + u] = 0xFFFF_FFFF
                    }
                }
            }
        }
    }

    @Test func whiteLettersOnScreentoneDoNotEraseTheDarkDrawing() throws {
        let w = reverseWidth
        var pixels = reverseTexture()
        drawReverseText(&pixels, left: 132, top: 70)
        let original = pixels
        let inkTool = try #require(MangaInk(pixels: pixels, width: w, height: w))
        let hints = inkTool.hints()
        #expect(hints.count == 1)
        var output = original
        let row = MangaBubble(box: try #require(hints.first), text: "白色对白", vertical: true)
        let patch = try #require(inkTool.clean(row, into: &output))
        #expect(patch.ink == 0xFFFF_FFFF)
        #expect(!output.contains(0xFFFF_FFFF))
        #expect(pixels == original)
        for i in output.indices where original[i] != 0xFFFF_FFFF {
            #expect(output[i] == original[i])
        }
    }

    @Test func separatedWhiteGroupsAreRecoverableFromCacheOrGapFill() throws {
        let w = reverseWidth
        var pixels = reverseTexture()
        drawReverseText(&pixels, left: 160, top: 70)
        drawReverseText(&pixels, left: 108, top: 121)
        let inkTool = try #require(MangaInk(pixels: pixels, width: w, height: w))
        let boxes = inkTool.hints()
        #expect(boxes.count == 2)
        let rows = boxes.map { MangaBubble(box: $0, text: "测试", vertical: true) }
        #expect(inkTool.plan([]).gaps == boxes)
        #expect(inkTool.plan([rows[0]]).gaps == [boxes[1]])
        #expect(!inkTool.plan(rows).incomplete)
    }

    @Test func horizontalReversedTextAndPlainPaperCanShareAPage() throws {
        let w = reverseWidth
        var pixels = reverseTexture()
        drawReverseText(&pixels, left: 34, top: 300, horizontal: true)
        for y in 240...399 {
            for x in 230..<410 {
                pixels[y * w + x] = 0xFFFF_FFFF
            }
        }
        var layer = [UInt32](repeating: 0, count: pixels.count)
        drawReverseText(&layer, left: 300, top: 301)
        for i in layer.indices where layer[i] == 0xFFFF_FFFF {
            pixels[i] = black
        }
        let inkTool = try #require(MangaInk(pixels: pixels, width: w, height: w))
        let patches = inkTool.hints().compactMap { box -> MangaInk.Patch? in
            inkTool.clean(MangaBubble(box: box, text: "字", vertical: true))
        }
        #expect(Set(patches.map(\.ink)) == Set([black, 0xFFFF_FFFF]))
    }

    @Test func emptyScreentoneAndBrightPanelEdgesAreNotDialogue() throws {
        let w = reverseWidth
        var page = reverseTexture()
        for y in 0..<w {
            for x in 230..<237 {
                page[y * w + x] = 0xFFFF_FFFF
            }
        }
        var x = 420
        while x <= 500 {
            page[300 * w + x] = 0xFFFF_FFFF
            x += 16
        }
        let inkTool = try #require(MangaInk(pixels: page, width: w, height: w))
        #expect(inkTool.hints().isEmpty)
    }

    // MARK: - Lettering / clean edge cases (MangaLetteringTest)

    @Test func clearGlyphsLeavesBorderAndSourceIntactOnTintedAndDarkPaper() throws {
        let sample = MangaBubble(
            box: MangaBox(left: 110, top: 150, right: 195, bottom: 335),
            text: "早上好！",
            vertical: true,
            bold: false
        )
        for color: UInt32 in [0xFFFF_FFFF, 0xFFFF_EEBB, 0xFF00_0000] {
            let glyphColor: UInt32 = color == 0xFF00_0000 ? 0xFFFF_FFFF : 0xFF00_0000
            var page = [UInt32](repeating: color, count: 200 * 200)
            for x in 0..<200 { page[24 * 200 + x] = glyphColor }
            let expected = page
            for x in 25...32 {
                for y in 34...42 { page[y * 200 + x] = glyphColor }
            }
            let original = page
            var output = page
            let inkTool = try #require(MangaInk(pixels: page, width: 200, height: 200))
            #expect(inkTool.clean(sample, into: &output) != nil)
            #expect(output == expected)
            #expect(page == original)
        }
    }

    @Test func refusesBlankAndBusyAreas() throws {
        let sample = MangaBubble(
            box: MangaBox(left: 110, top: 150, right: 195, bottom: 335),
            text: "早上好！",
            vertical: true,
            bold: false
        )
        let blank = [UInt32](repeating: 0xFFFF_FFFF, count: 40_000)
        let blankTool = try #require(MangaInk(pixels: blank, width: 200, height: 200))
        var blankOutput = blank
        #expect(blankTool.clean(sample, into: &blankOutput) == nil)

        var busy = [UInt32](repeating: 0, count: 40_000)
        for i in busy.indices { busy[i] = UInt32(truncatingIfNeeded: i &* 123_457) }
        let busyTool = try #require(MangaInk(pixels: busy, width: 200, height: 200))
        var busyOutput = busy
        #expect(busyTool.clean(sample, into: &busyOutput) == nil)
    }
}
