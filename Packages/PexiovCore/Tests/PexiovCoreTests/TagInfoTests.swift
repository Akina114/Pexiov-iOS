import Foundation
import Testing
@testable import PexiovCore

@Suite struct TagInfoTests {

    @Test func parseTagInfoWithPixpedia() throws {
        let body = """
        {"body":{"tag":"猫","pixpedia":{"abstract":"关于猫的标签","image":"https://i.pximg.net/tag.jpg"}}}
        """
        let info = try #require(TagInfoParsers.parse(body, fallbackTag: "fallback"))
        #expect(info.tag == "猫")
        #expect(info.abstract == "关于猫的标签")
        #expect(info.coverUrl == "https://i.pximg.net/tag.jpg")
        #expect(info.hasPixpedia)
    }

    @Test func parseTagInfoFallbacksAndMissing() throws {
        let noPedia = try #require(TagInfoParsers.parse(#"{"body":{"tag":""}}"#, fallbackTag: "猫"))
        #expect(noPedia.tag == "猫")
        #expect(!noPedia.hasPixpedia)
        let blankAbstract = try #require(TagInfoParsers.parse(
            #"{"body":{"tag":"猫","pixpedia":{"abstract":"  ","image":"x"}}}"#,
            fallbackTag: "其他"
        ))
        #expect(!blankAbstract.hasPixpedia)
        #expect(TagInfoParsers.parse("{}", fallbackTag: "猫") == nil)
        #expect(TagInfoParsers.parse("bad", fallbackTag: "猫") == nil)
    }

    @Test func tagInfoUrl() {
        #expect(PixivUrls.tagInfo("猫") == "https://www.pixiv.net/ajax/search/tags/%E7%8C%AB")
    }
}
