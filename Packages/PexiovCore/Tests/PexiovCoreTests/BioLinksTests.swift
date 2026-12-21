import Testing
@testable import PexiovCore

@Suite struct BioLinksTests {

    @Test func plainTextStaysOneSegment() {
        let text = "心温まるかわいいものが好きです('ω')\nよろしくお願いします"
        #expect(BioLinks.parse(text) == [BioSegment(text: text)])
        #expect(BioLinks.parse("").isEmpty)
    }

    @Test func findsHttpAndWwwLinksWithChinesePunctuation() {
        let text = "推特 https://twitter.com/daddymulk2013，主页 www.pixiv.net/users/123。"
        let parts = BioLinks.parse(text)
        #expect(parts.count == 5)
        #expect(parts[0] == BioSegment(text: "推特 "))
        #expect(parts[1] == BioSegment(text: "https://twitter.com/daddymulk2013", url: "https://twitter.com/daddymulk2013"))
        #expect(parts[2] == BioSegment(text: "，主页 "))
        #expect(parts[3] == BioSegment(text: "www.pixiv.net/users/123", url: "https://www.pixiv.net/users/123"))
        #expect(parts[4] == BioSegment(text: "。"))
        #expect(parts.map(\.text).joined() == text)
    }

    @Test func trimsTrailingParenthesesAndEnglishPunctuation() {
        let text = "(see https://example.com/a_(b)) and http://example.com/x."
        let links = BioLinks.parse(text).filter { $0.url != nil }
        #expect(links.map { $0.url ?? "" } == ["https://example.com/a_(b)", "http://example.com/x"])
        let wrapped = BioLinks.parse("（https://example.com/y）")
        #expect(wrapped.first(where: { $0.url != nil })?.url == "https://example.com/y")
        #expect(BioLinks.parse("没有链接的文字").first?.url == nil)
        #expect(BioLinks.parse("https://") == [BioSegment(text: "https://")])
        #expect(BioLinks.parse("https://").first?.url == nil)
    }
}
