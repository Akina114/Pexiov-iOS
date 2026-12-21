import Testing
@testable import PexiovCore

@Suite struct SearchQueryTests {

    @Test func parsesKeywordsAndHashTags() {
        let keyword = SearchQuery.parse("blue sky")
        #expect(keyword.keywords == ["blue", "sky"])
        #expect(keyword.tags.isEmpty)
        #expect(keyword.isKeywordOnly)
        #expect(keyword.keywordWord == "blue sky")

        let tags = SearchQuery.parse("#猫 #女の子 ＃オリジナル")
        #expect(tags.keywords.isEmpty)
        #expect(tags.tags == ["猫", "女の子", "オリジナル"])
        #expect(tags.isTagOnly)
        #expect(tags.tagWord == "猫 女の子 オリジナル")

        let mixed = SearchQuery.parse("room #猫 #女の子")
        #expect(mixed.keywords == ["room"])
        #expect(mixed.tags == ["猫", "女の子"])
        #expect(mixed.isMixed)
        #expect(mixed.keywordWord == "room")
        #expect(mixed.word == "room 猫 女の子")
    }

    @Test func dedupesCaseInsensitiveAndIgnoresBareHash() {
        let parsed = SearchQuery.parse("Cat cat #Cat #cat #")
        #expect(parsed.keywords == ["Cat"])
        #expect(parsed.tags == ["Cat"])
        #expect(!parsed.isEmpty)
        #expect(SearchQuery.parse("   ").isEmpty)
    }

    @Test func tagTokenAddsHashOnce() {
        #expect(SearchQuery.tagToken("猫") == "#猫")
        #expect(SearchQuery.tagToken("#猫") == "#猫")
        #expect(SearchQuery.tagToken("＃猫") == "#猫")
        #expect(SearchQuery.tagToken("  ") == "")
        #expect(SearchQuery.tagToken("#") == "")
    }
}
