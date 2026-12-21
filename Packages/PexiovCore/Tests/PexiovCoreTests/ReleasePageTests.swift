import Testing
@testable import PexiovCore

@Suite struct ReleasePageTests {

    @Test func stableTagValidation() {
        #expect(ReleasePage.isStable("v1.6.107"))
        #expect(ReleasePage.isStable("1.6.107"))
        #expect(!ReleasePage.isStable("v1.6.107-beta"))
        #expect(!ReleasePage.isStable("latest"))
        #expect(!ReleasePage.isStable("v1"))
        #expect(!ReleasePage.isStable(""))
    }

    @Test func tagFromRedirectLocation() {
        #expect(ReleasePage.tag(from: "https://github.com/Akina114/Pexiov-iOS/releases/tag/v1.6.107") == "v1.6.107")
        #expect(ReleasePage.tag(from: "/Akina114/Pexiov-iOS/releases/tag/1.6.107") == "1.6.107")
        #expect(ReleasePage.tag(from: "https://github.com/Akina114/Pexiov-iOS/releases/tag/v1.6.107/anything") == "v1.6.107")
        #expect(ReleasePage.tag(from: "https://github.com/Akina114/Pexiov-iOS/releases") == nil)
        #expect(ReleasePage.tag(from: "https://github.com/Akina114/Pexiov-iOS/releases/tag/v1.6.107-rc1") == nil)
        #expect(ReleasePage.tag(from: nil) == nil)
    }

    @Test func parseNotesStripsHtmlAndDecodesEntities() {
        let html = """
        <html><body><div data-test-selector="body-content"><h3>更新</h3>
        <ul><li>修复 &quot;详情页&quot;</li><li>A &amp; B</li></ul>
        <p>第一行<br/>第二行</p><pre><code>&lt;tag&gt;</code></pre></div><div>后面</div></body></html>
        """
        let notes = ReleasePage.parseNotes(html)
        #expect(notes.contains("• 修复 \"详情页\""))
        #expect(notes.contains("• A & B"))
        #expect(notes.contains("第一行\n第二行"))
        #expect(notes.contains("<tag>"))
        #expect(!notes.contains("后面"))
        #expect(!notes.contains("<code>"))
        #expect(!notes.hasSuffix("\n"))
    }

    @Test func parseNotesReturnsEmptyWhenMarkupIsMissingOrBroken() {
        #expect(ReleasePage.parseNotes("") == "")
        #expect(ReleasePage.parseNotes("<div>no marker</div>") == "")
        #expect(ReleasePage.parseNotes("<div data-test-selector=\"body-content\">没有结束") == "")
    }
}
