import XCTest
@testable import PexiovCore

/// BioLinks 的纯单测（对照原项目 BioLinksTest.kt）。
final class BioLinksTests: XCTestCase {

    func testPlainTextStaysOneSegment() {
        let text = "心温まるかわいいものが好きです('ω')\nよろしくお願いします"
        XCTAssertEqual(BioLinks.parse(text), [BioSegment(text: text)])
        XCTAssertEqual(BioLinks.parse(""), [])
    }

    func testFindsHttpAndWwwLinksWithChinesePunctuation() {
        let text = "推特 https://twitter.com/daddymulk2013，主页 www.pixiv.net/users/123。"
        let parts = BioLinks.parse(text)
        XCTAssertEqual(parts.count, 5)
        XCTAssertEqual(parts[0], BioSegment(text: "推特 "))
        XCTAssertEqual(
            parts[1],
            BioSegment(text: "https://twitter.com/daddymulk2013", url: "https://twitter.com/daddymulk2013")
        )
        XCTAssertEqual(parts[2], BioSegment(text: "，主页 "))
        XCTAssertEqual(parts[3], BioSegment(text: "www.pixiv.net/users/123", url: "https://www.pixiv.net/users/123"))
        XCTAssertEqual(parts[4], BioSegment(text: "。"))
        XCTAssertEqual(parts.map(\.text).joined(), text)
    }

    func testTrimsTrailingParenthesesAndEnglishPunctuation() {
        let text = "(see https://example.com/a_(b)) and http://example.com/x."
        let links = BioLinks.parse(text).filter { $0.url != nil }
        XCTAssertEqual(links.map { $0.url ?? "" }, ["https://example.com/a_(b)", "http://example.com/x"])
        let wrapped = BioLinks.parse("（https://example.com/y）")
        XCTAssertEqual(wrapped.first(where: { $0.url != nil })?.url, "https://example.com/y")
        XCTAssertNil(BioLinks.parse("没有链接的文字").first?.url)
        XCTAssertEqual(BioLinks.parse("https://"), [BioSegment(text: "https://")])
        XCTAssertNil(BioLinks.parse("https://").first?.url)
    }
}
