import XCTest
@testable import PexiovCore

/// TagInfo / 标签译文解析的纯单测（对照原项目 TagInfoTest.kt）。
final class TagInfoTests: XCTestCase {

    func testWebIllustKeepsTagTranslations() throws {
        let body = """
            {"body":{"id":"555","title":"详情","userId":"66","userName":"作者",
             "tags":{"tags":[
               {"tag":"初音ミク","translation":{"en":"初音未来"}},
               {"tag":"VOCALOID"},
               {"tag":"本家","translation":{"en":"原作"}},
               {"tag":"空译名","translation":{"en":"  "}}
             ]},"urls":{"thumb":"https://i.pximg.net/t.jpg"}}}
        """
        let illust = try XCTUnwrap(PixivParsers.parseWebIllust(body))
        XCTAssertEqual(illust.tags, ["初音ミク", "VOCALOID", "本家", "空译名"])
        XCTAssertEqual(illust.tagTranslations, ["初音ミク": "初音未来", "本家": "原作"])
    }

    func testTagInfoCarriesTranslationReadingRelatedTagsAndDescription() throws {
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
        let info = try XCTUnwrap(
            TagInfoParsers.parse(body, fallbackTag: "初音ミク", locale: Locale(identifier: "zh-Hans-CN"))
        )
        XCTAssertTrue(info.hasPixpedia)
        XCTAssertEqual(info.translationLang, "zh")
        XCTAssertEqual(info.abstract, "电子歌姬")
        XCTAssertEqual(info.translation, "初音未来")
        XCTAssertEqual(info.yomigana, "はつねみく")
        XCTAssertEqual(info.romaji, "hatsunemiku")
        XCTAssertEqual(info.siblings, ["KAITO", "巡音ルカ"])
        XCTAssertEqual(info.children, ["桜ミク", "雪ミク"])
        XCTAssertEqual(info.parentTag, "VOCALOID")
        XCTAssertTrue(info.description.contains("#VOCALOID"))
        XCTAssertTrue(info.description.contains("初音ミク（はつねみく）は"))
    }

    func testTagInfoFallsBackToBreadcrumbParentAndSearchTotal() throws {
        let body = """
            {"error":false,"body":{"tag":"桜ミク",
             "pixpedia":{"abstract":"a","image":"https://i.pximg.net/c.jpg"},
             "breadcrumbs":{"successor":[{"tag":"初音ミク"},{"tag":"桜ミク"}],"current":[]},
             "tagTranslation":{"桜ミク":{"en":"sakura miku","zh":"樱未来"}}}}
        """
        let info = try XCTUnwrap(
            TagInfoParsers.parse(body, fallbackTag: "桜ミク", locale: Locale(identifier: "en-US"))
        )
        XCTAssertEqual(info.parentTag, "初音ミク")
        XCTAssertEqual(info.translation, "sakura miku")
        XCTAssertEqual(info.translationLang, "en")
        let search = #"{"body":{"illustManga":{"total":10599,"data":[]}}}"#
        XCTAssertEqual(PixivParsers.parseWebSearchTotal(search), 10599)
        XCTAssertEqual(PixivParsers.parseWebSearchTotal("{}"), 0)
    }

    func testTagWithoutPixpediaIsNotShownAsCard() throws {
        let body = #"{"error":false,"body":{"tag":"無名","tagTranslation":{"無名":{"zh":"无名"}}}}"#
        let info = try XCTUnwrap(
            TagInfoParsers.parse(body, fallbackTag: "無名", locale: Locale(identifier: "zh-Hans-CN"))
        )
        XCTAssertEqual(info.translation, "无名")
        XCTAssertFalse(info.hasPixpedia)
    }

    func testWebAcceptLanguageFollowsLocale() {
        XCTAssertEqual(I18n.webAcceptLanguage(locale: Locale(identifier: "zh-Hans-CN")), "zh-CN")
        XCTAssertEqual(I18n.webAcceptLanguage(locale: Locale(identifier: "zh-Hant-TW")), "zh-TW")
        XCTAssertEqual(I18n.webAcceptLanguage(locale: Locale(identifier: "ja-JP")), "ja-JP")
        XCTAssertEqual(I18n.webAcceptLanguage(locale: Locale(identifier: "en-US")), "en-US")
    }
}
