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

    @Test func webIllustKeepsTagTranslations() throws {
        let body = """
            {"body":{"id":"555","title":"详情","userId":"66","userName":"作者",
             "tags":{"tags":[
               {"tag":"初音ミク","translation":{"en":"初音未来"}},
               {"tag":"VOCALOID"},
               {"tag":"本家","translation":{"en":"原作"}},
               {"tag":"空译名","translation":{"en":"  "}}
             ]},"urls":{"thumb":"https://i.pximg.net/t.jpg"}}}
        """
        let illust = try #require(PixivParsers.parseWebIllust(body))
        #expect(illust.tags == ["初音ミク", "VOCALOID", "本家", "空译名"])
        #expect(illust.tagTranslations == ["初音ミク": "初音未来", "本家": "原作"])
    }

    @Test func tagInfoCarriesTranslationReadingRelatedTagsAndDescription() throws {
        let body = """
            {"error":false,"body":{"tag":"初音ミク","word":"初音ミク",
             "pixpedia":{"abstract":"电子歌姬","image":"https://i.pximg.net/c.jpg",
               "yomigana":"はつねみく","siblingsTags":["KAITO","巡音ルカ"],
               "childrenTags":["桜ミク","雪ミク"],"parentTag":"VOCALOID",
               "description":{"ja":[
                 {"type":"text","content":"初音ミク（はつねみく）は"},
                 {"type":"tag","content":"VOCALOID"},
                 {"type":"text","content":"を代表する存在。"}
               ]}},
             "tagTranslation":{"初音ミク":{"en":"hatsune miku","zh":"初音未来","romaji":"hatsunemiku"}}}}
        """
        let info = try #require(TagInfoParsers.parse(body, fallbackTag: "初音ミク", locale: Locale(identifier: "zh-Hans-CN")))
        #expect(info.hasPixpedia)
        #expect(info.translationLang == "zh")
        #expect(info.abstract == "电子歌姬")
        #expect(info.translation == "初音未来")
        #expect(info.yomigana == "はつねみく")
        #expect(info.romaji == "hatsunemiku")
        #expect(info.siblings == ["KAITO", "巡音ルカ"])
        #expect(info.children == ["桜ミク", "雪ミク"])
        #expect(info.parentTag == "VOCALOID")
        #expect(info.description.contains("#VOCALOID"))
        #expect(info.description.contains("初音ミク（はつねみく）は"))
    }

    @Test func tagInfoFallsBackToBreadcrumbParentAndSearchTotal() throws {
        let body = """
            {"error":false,"body":{"tag":"桜ミク",
             "pixpedia":{"abstract":"a","image":"https://i.pximg.net/c.jpg"},
             "breadcrumbs":{"successor":[{"tag":"初音ミク"},{"tag":"桜ミク"}],"current":[]},
             "tagTranslation":{"桜ミク":{"en":"sakura miku","zh":"樱未来"}}}}
        """
        let info = try #require(TagInfoParsers.parse(body, fallbackTag: "桜ミク", locale: Locale(identifier: "en-US")))
        #expect(info.parentTag == "初音ミク")
        #expect(info.translation == "sakura miku")
        #expect(info.translationLang == "en")
        let search = #"{"body":{"illustManga":{"total":10599,"data":[]}}}"#
        #expect(PixivParsers.parseWebSearchTotal(search) == 10599)
        #expect(PixivParsers.parseWebSearchTotal("{}") == 0)
    }

    @Test func tagWithoutPixpediaIsNotShownAsCard() throws {
        let body = #"{"error":false,"body":{"tag":"無名","tagTranslation":{"無名":{"zh":"无名"}}}}"#
        let info = try #require(TagInfoParsers.parse(body, fallbackTag: "無名", locale: Locale(identifier: "zh-Hans-CN")))
        #expect(info.translation == "无名")
        #expect(!info.hasPixpedia)
    }

    @Test func webAcceptLanguageFollowsLocale() {
        #expect(I18n.webAcceptLanguage(locale: Locale(identifier: "zh-Hans-CN")) == "zh-CN")
        #expect(I18n.webAcceptLanguage(locale: Locale(identifier: "zh-Hant-TW")) == "zh-TW")
        #expect(I18n.webAcceptLanguage(locale: Locale(identifier: "ja-JP")) == "ja-JP")
        #expect(I18n.webAcceptLanguage(locale: Locale(identifier: "en-US")) == "en-US")
    }
}
