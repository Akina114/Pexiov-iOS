import Foundation
import Testing
@testable import PexiovCore

@Suite struct CollectionTests {

    @Test func searchUrlUsesArrayTagParameter() throws {
        let url = try #require(CollectionParsers.searchURL(tags: ["猫 猫", " "], offset: 40))
        #expect(url.host == "www.pixiv.net")
        #expect(url.path == "/ajax/collections/search")
        #expect(url.absoluteString.contains("limit=40"))
        #expect(url.absoluteString.contains("offset=40"))
        #expect(url.absoluteString.contains("tags%5B0%5D="))
        #expect(!url.absoluteString.contains("tags%5B1%5D="))
        let empty = try #require(CollectionParsers.searchURL(tags: [], offset: -5))
        #expect(empty.absoluteString.contains("offset=0"))
        #expect(!empty.absoluteString.contains("tags"))
    }

    @Test func parseSearchItems() {
        let body = """
        {"body":{"thumbnails":{"collection":[
          {"id":"123","title":"我的珍藏","userId":"55","userName":"作者","profileImageUrl":"https://a/p.png",
           "thumbnailImageUrl":"https://i.pximg.net/thumbnail/img.jpg","tags":["猫","日常"],
           "viewCount":42,"xRestrict":"1","publishedDateTime":"2026-01-01T00:00:00+09:00"},
          {"id":"","title":"skip"},
          {"title":"missing id"}
        ]}}}
        """
        let items = CollectionParsers.parseSearch(body)
        #expect(items.count == 1)
        let item = items[0]
        #expect(item.id == "123")
        #expect(item.title == "我的珍藏")
        #expect(item.userId == 55)
        #expect(item.userName == "作者")
        #expect(item.coverUrl == "https://i.pximg.net/thumbnail/img.jpg?format=png")
        #expect(item.tags == ["猫", "日常"])
        #expect(item.viewCount == 42)
        #expect(item.xRestrict == 1)
        #expect(item.webUrl == "https://www.pixiv.net/collections/123")
        #expect(CollectionParsers.parseSearch("").isEmpty)
        #expect(CollectionParsers.parseSearch("not json").isEmpty)
        #expect(CollectionParsers.parseSearch(#"{"body":{}}"#).isEmpty)
    }

    @Test func parseRecommendedTags() {
        let body = #"{"body":{"recommendedTags":["猫","风景",null,"漫画"]}}"#
        #expect(CollectionParsers.parseRecommendedTags(body) == ["猫", "风景", "漫画"])
        #expect(CollectionParsers.parseRecommendedTags("{}").isEmpty)
    }

    @Test func parseDetailTiles() {
        let html = """
        <div data-ga4-entity-id="illust/100"><img src="https://i.pximg.net/1.jpg" alt="标题A - 画师Aのイラスト"></div>
        <div data-ga4-entity-id="novel/200"><img src="https://i.pximg.net/2.jpg" alt="小说B - 作者Bの小説"></div>
        <div data-ga4-entity-id="illust/100"><img src="https://i.pximg.net/dup.jpg" alt="重复 - Xのイラスト"></div>
        <div data-ga4-entity-id="other/300"><img src="https://i.pximg.net/3.jpg" alt="忽略"></div>
        """
        let works = CollectionParsers.parseDetail(html)
        #expect(works.count == 2)
        #expect(works[0].id == 100)
        #expect(works[0].kind == "illust")
        #expect(works[0].title == "标题A")
        #expect(works[0].userName == "画师A")
        #expect(works[1].id == 200)
        #expect(works[1].kind == "novel")
        #expect(works[1].title == "小说B")
        #expect(works[1].userName == "作者B")
        #expect(CollectionParsers.parseDetail("<html></html>").isEmpty)
    }
}
