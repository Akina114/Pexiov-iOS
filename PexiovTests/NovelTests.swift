import XCTest
@testable import PexiovCore

/// NovelParsers 的纯单测：字段口径、`<br />` 清洗、正文取 `content`（对照原项目 NovelTest.kt）。
final class NovelTests: XCTestCase {

    func testParseSearchReadsListFields() {
        let body = """
            {"body":{"novel":{"data":[
              {"id":"29900720","title":"可怕的发情期！","userName":"作者","userId":"111",
               "description":"第一行<br />第二行","tags":["纯爱","猫耳"],"textCount":5613,
               "bookmarkCount":7,"url":"https://i.pximg.net/c/600x600/novel-cover-master/a_master1200.jpg",
               "createDate":"2026-12-16T12:40:41+09:00","isOriginal":true}
            ]}}}
        """
        let items = NovelParsers.parseSearch(body)
        XCTAssertEqual(items.count, 1)
        let novel = items[0]
        XCTAssertEqual(novel.id, 29900720)
        XCTAssertEqual(novel.title, "可怕的发情期！")
        XCTAssertEqual(novel.description, "第一行\n第二行")
        XCTAssertEqual(novel.tags, ["纯爱", "猫耳"])
        XCTAssertEqual(novel.textCount, 5613)
        XCTAssertEqual(novel.charLabel, L10n.commonChars(5613))
        XCTAssertTrue(novel.isOriginal)
    }

    func testParseDetailReadsContentAndSeries() {
        let body = """
            {"body":{"id":"29900720","title":"可怕的发情期！","userName":"作者","userId":"111",
              "description":"说明<br />文字","content":"正文第一段\\n\\n正文第二段",
              "characterCount":5613,"readingTime":841,"bookmarkCount":7,"viewCount":1234,
              "url":"https://i.pximg.net/c/600x600/novel-cover-master/a_master1200.jpg",
              "tags":{"tags":[{"tag":"纯爱"},{"tag":"猫耳"}]},
              "seriesNavData":{"seriesId":16767031,"title":"系列名","order":4}}}
        """
        let novel = NovelParsers.parseDetail(body)
        XCTAssertNotNil(novel)
        XCTAssertEqual(novel?.content, "正文第一段\n\n正文第二段")
        XCTAssertEqual(novel?.characterCount, 5613)
        XCTAssertEqual(novel?.readMinutes, 14)
        XCTAssertEqual(novel?.tags, ["纯爱", "猫耳"])
        XCTAssertEqual(novel?.seriesId, 16767031)
        XCTAssertEqual(novel?.seriesTitle, "系列名")
        XCTAssertEqual(novel?.seriesOrder, 4)
        XCTAssertEqual(novel?.description, "说明\n文字")
    }

    func testParseDetailReturnsNullForEmptyBody() {
        XCTAssertNil(NovelParsers.parseDetail("{}"))
        XCTAssertNil(NovelParsers.parseDetail("not json"))
        XCTAssertTrue(NovelParsers.parseSearch("{}").isEmpty)
    }
}
