import Foundation
import Testing
@testable import PexiovCore

@Suite struct MangaTextLayoutTests {

    private func layout(
        _ text: String,
        vertical: Bool,
        along: Float = 40,
        across: Float = 50
    ) -> MangaTextLayout? {
        MangaTextLayoutEngine.layout(
            text: text,
            vertical: vertical,
            along: along,
            across: across,
            maxSize: 10
        ) { text in
            Float(text.unicodeScalars.count)
        }
    }

    @Test func balancesShortFinalLinesInBothDirections() throws {
        for vertical in [true, false] {
            let result = try #require(layout("一二三四五六七八九", vertical: vertical))
            #expect(result.lines == ["一二三", "四五六", "七八九"])
            #expect(abs(result.size - 10) < 0.001)
        }
    }

    @Test func keepsPunctuationWithNeighbours() throws {
        for vertical in [true, false] {
            let result = try #require(layout("好啊「你好」，世界！", vertical: vertical))
            #expect(result.lines.joined() == "好啊「你好」，世界！")
            let forbiddenFirst: Set<Character> = ["」", "，", "！"]
            #expect(result.lines.allSatisfy { line in
                guard let first = line.first, let last = line.last else { return false }
                return !forbiddenFirst.contains(first) && last != "「"
            })
            #expect(result.lines.allSatisfy { Float($0.count) * result.size <= 40.001 })
        }
    }

    @Test func respectsWordsAndExplicitParagraphs() throws {
        let result = try #require(layout("  Good   day!\r\n\nHello world  ", vertical: false, along: 90))
        #expect(result.lines == ["Good day!", "Hello", "world"])
    }

    @Test func shrinksForCrossAxisAndKeepsSurrogatePairsWhole() throws {
        let result = try #require(layout("𠀀\n𠀁\n𠀂", vertical: true, along: 80, across: 20))
        #expect(result.lines == ["𠀀", "𠀁", "𠀂"])
        #expect(abs(result.size - 20.0 / 3.44) < 0.001)
    }

    @Test func boundsWorkOnLongInputAndSignalsTruncation() throws {
        let result = try #require(layout(String(repeating: "𠀀", count: 50_000), vertical: true))
        #expect(result.lines.joined() == String(repeating: "𠀀", count: 255) + "…")
        #expect(result.size > 0)
    }

    @Test func verticalQuotesAndLongRuns() throws {
        let vertical = try #require(layout("“好”", vertical: true))
        #expect(vertical.lines == ["「好」"])
        let horizontal = try #require(layout("“好”", vertical: false))
        #expect(horizontal.lines == ["“好”"])
        let text = String(repeating: "a", count: 65)
        let result = try #require(layout(text, vertical: false, along: 40, across: 80))
        #expect(result.lines.joined() == text)
        #expect(result.lines.allSatisfy { Float($0.count) * result.size <= 40.001 })
    }

    @Test func rejectsEmptyAndInvalidInput() {
        #expect(layout(" \n\t", vertical: true) == nil)
        #expect(layout("字", vertical: true, along: 0) == nil)
        #expect(layout("字", vertical: true, across: .nan) == nil)
    }
}
