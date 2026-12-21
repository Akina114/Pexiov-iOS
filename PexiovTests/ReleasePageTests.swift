import XCTest
@testable import PexiovCore

/// ReleasePage 的纯单测：正式版 tag 校验、跳转地址取 tag、发布页说明去 HTML（对照原项目 ReleasePageTest）。
final class ReleasePageTests: XCTestCase {

    func testStableTagValidation() {
        XCTAssertTrue(ReleasePage.isStable("v1.6.107"))
        XCTAssertTrue(ReleasePage.isStable("1.6.107"))
        XCTAssertFalse(ReleasePage.isStable("v1.6.107-beta"))
        XCTAssertFalse(ReleasePage.isStable("latest"))
        XCTAssertFalse(ReleasePage.isStable("v1"))
        XCTAssertFalse(ReleasePage.isStable(""))
    }

    func testTagFromRedirectLocation() {
        XCTAssertEqual(
            ReleasePage.tag(from: "https://github.com/Akina114/Pexiov-iOS/releases/tag/v1.6.107"),
            "v1.6.107"
        )
        XCTAssertEqual(ReleasePage.tag(from: "/Akina114/Pexiov-iOS/releases/tag/1.6.107"), "1.6.107")
        XCTAssertEqual(
            ReleasePage.tag(from: "https://github.com/Akina114/Pexiov-iOS/releases/tag/v1.6.107/anything"),
            "v1.6.107"
        )
        XCTAssertNil(ReleasePage.tag(from: "https://github.com/Akina114/Pexiov-iOS/releases"))
        XCTAssertNil(ReleasePage.tag(from: "https://github.com/Akina114/Pexiov-iOS/releases/tag/v1.6.107-rc1"))
        XCTAssertNil(ReleasePage.tag(from: nil))
    }

    func testParseNotesStripsHtmlAndDecodesEntities() {
        let html = """
        <html><body><div data-test-selector="body-content"><h3>更新</h3>
        <ul><li>修复 &quot;详情页&quot;</li><li>A &amp; B</li></ul>
        <p>第一行<br/>第二行</p><pre><code>&lt;tag&gt;</code></pre></div><div>后面</div></body></html>
        """
        let notes = ReleasePage.parseNotes(html)
        XCTAssertTrue(notes.contains("• 修复 \"详情页\""))
        XCTAssertTrue(notes.contains("• A & B"))
        XCTAssertTrue(notes.contains("第一行\n第二行"))
        XCTAssertTrue(notes.contains("<tag>"))
        XCTAssertFalse(notes.contains("后面"))
        XCTAssertFalse(notes.contains("<code>"))
        XCTAssertFalse(notes.hasSuffix("\n"))
    }

    func testParseNotesReturnsEmptyWhenMarkupIsMissingOrBroken() {
        XCTAssertEqual(ReleasePage.parseNotes(""), "")
        XCTAssertEqual(ReleasePage.parseNotes("<div>no marker</div>"), "")
        XCTAssertEqual(ReleasePage.parseNotes("<div data-test-selector=\"body-content\">没有结束"), "")
    }
}
