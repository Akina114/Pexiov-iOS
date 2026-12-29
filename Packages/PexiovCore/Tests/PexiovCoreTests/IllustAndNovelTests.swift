import Foundation
import Testing
@testable import PexiovCore

@Suite struct IllustTests {

    private func illustWithUrl(_ url: String) -> Illust {
        Illust(rank: 1, id: 1, title: "t", userName: "u", userId: 0, tags: [], width: 0, height: 0, viewCount: 0, thumbUrl: url)
    }

    @Test func masterUrlStripsCropSegment() {
        let thumb = "https://i.pximg.net/c/240x480/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg"
        #expect(illustWithUrl(thumb).masterUrl == "https://i.pximg.net/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg")
    }

    @Test func masterUrlKeepsUrlWithoutCropSegment() {
        let original = "https://i.pximg.net/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg"
        #expect(illustWithUrl(original).masterUrl == original)
    }

    @Test func masterUrlKeepsShortOrUnusualUrls() {
        #expect(illustWithUrl("").masterUrl == "")
        #expect(illustWithUrl("https://i.pximg.net/a/b").masterUrl == "https://i.pximg.net/a/b")
        #expect(illustWithUrl("https://i.pximg.net/x/240x480/img/a.jpg").masterUrl == "https://i.pximg.net/x/240x480/img/a.jpg")
        #expect(illustWithUrl("https://i.pximg.net/c/thumb/img/a.jpg").masterUrl == "https://i.pximg.net/c/thumb/img/a.jpg")
    }

    @Test func pageUrlReplacesPageIndexAndKeepsSuffix() {
        let thumb = "https://i.pximg.net/c/540x540/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg"
        let illust = illustWithUrl(thumb)
        #expect(illust.pageUrl(0) == illust.masterUrl)
        #expect(illust.pageUrl(0, thumb: true) == "https://i.pximg.net/c/540x540_70/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg")
        #expect(illust.pageUrl(3) == "https://i.pximg.net/img-master/img/2026/12/15/00/00/00/123456_p3_master1200.jpg")
        #expect(illust.pageUrl(3, thumb: true) == "https://i.pximg.net/c/540x540_70/img-master/img/2026/12/15/00/00/00/123456_p3_master1200.jpg")
    }

    @Test func pageUrlsCoversAllPages() {
        let thumb = "https://i.pximg.net/c/540x540/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg"
        var illust = illustWithUrl(thumb)
        illust.pageCount = 3
        #expect(illust.pageUrls.count == 3)
        #expect(illust.pageUrls[2].hasSuffix("_p2_master1200.jpg"))
    }

    @Test func pageLabelOnlyForMultiPage() {
        let thumb = "https://i.pximg.net/a_p0_b.jpg"
        #expect(illustWithUrl(thumb).pageLabel == nil)
        var one = illustWithUrl(thumb)
        one.pageCount = 1
        #expect(one.pageLabel == nil)
        var six = illustWithUrl(thumb)
        six.pageCount = 6
        #expect(six.pageLabel == "6P")
    }

    @Test func masterUrlUpgradesSquareThumbToFullMaster() {
        let square = "https://i.pximg.net/c/250x250_80_a2/img-master/img/2026/02/08/09/04/02/140911578_p0_square1200.jpg"
        #expect(illustWithUrl(square).masterUrl == "https://i.pximg.net/img-master/img/2026/02/08/09/04/02/140911578_p0_master1200.jpg")
    }

    @Test func masterUrlRewritesCustomThumbPath() {
        let custom = "https://i.pximg.net/c/250x250_80_a2/custom-thumb/img/2026/12/13/00/01/27/153163658_p0_custom1200.jpg"
        #expect(illustWithUrl(custom).masterUrl == "https://i.pximg.net/img-master/img/2026/12/13/00/01/27/153163658_p0_master1200.jpg")
    }
}

@Suite struct NovelTests {

    @Test func parseSearchReadsListFields() {
        let body = """
            {"body":{"novel":{"data":[
               {"id":"29900720","title":"可怕的发情期！","userName":"作者","userId":"111",
               "description":"第一行<br />第二行","tags":["纯爱","猫耳"],"textCount":5613,
               "bookmarkCount":7,"url":"https://i.pximg.net/c/600x600/novel-cover-master/a_master1200.jpg",
               "createDate":"2026-12-16T12:40:41+09:00","isOriginal":true,"xRestrict":1}
            ]}}}
        """
        let items = NovelParsers.parseSearch(body)
        #expect(items.count == 1)
        let novel = items[0]
        #expect(novel.id == 29900720)
        #expect(novel.title == "可怕的发情期！")
        #expect(novel.description == "第一行\n第二行")
        #expect(novel.tags == ["纯爱", "猫耳"])
        #expect(novel.textCount == 5613)
        #expect(novel.charLabel == L10n.commonChars(5613))
        #expect(novel.isOriginal)
        #expect(novel.xRestrict == 1)
    }

    @Test func parseDetailReadsContentAndSeries() {
        let body = """
            {"body":{"id":"29900720","title":"可怕的发情期！","userName":"作者","userId":"111",
              "description":"说明<br />文字","content":"正文第一段\\n\\n正文第二段",
              "characterCount":5613,"readingTime":841,"bookmarkCount":7,"viewCount":1234,
              "url":"https://i.pximg.net/c/600x600/novel-cover-master/a_master1200.jpg",
              "tags":{"tags":[
                {"tag":"纯爱","translation":{"en":"pure love","zh":"纯爱"}},
                {"tag":"猫耳","translation":{"en":"cat ears"}}
              ]},
              "seriesNavData":{"seriesId":16767031,"title":"系列名","order":4}}}
        """
        let novel = NovelParsers.parseDetail(body)
        #expect(novel != nil)
        #expect(novel?.content == "正文第一段\n\n正文第二段")
        #expect(novel?.characterCount == 5613)
        #expect(novel?.readMinutes == 14)
        #expect(novel?.tags == ["纯爱", "猫耳"])
        #expect(novel?.tagTranslations == ["猫耳": "cat ears"])
        #expect(novel?.seriesId == 16767031)
        #expect(novel?.seriesTitle == "系列名")
        #expect(novel?.seriesOrder == 4)
        #expect(novel?.description == "说明\n文字")
    }

    @Test func novelCodableKeepsTagTranslations() throws {
        let novel = Novel(
            id: 1,
            title: "标题",
            userName: "作者",
            userId: 2,
            description: "简介",
            tags: ["猫耳"],
            tagTranslations: ["猫耳": "cat ears"],
            textCount: 100,
            bookmarkCount: 3,
            coverUrl: "https://example.com/a.jpg",
            createDate: "2026-12-22"
        )
        let data = try JSONEncoder().encode(novel)
        let decoded = try JSONDecoder().decode(Novel.self, from: data)
        #expect(decoded.tagTranslations == ["猫耳": "cat ears"])
    }

    @Test func webviewNovelFallbackFillsR18Content() {
        let html = """
        <!DOCTYPE html><html><body><script>
        Object.defineProperty(window, 'pixiv', { value: { novel: {"id":"23921424","title":"第一卷 日常篇","userId":"102836779","userName":"以尘","tags":["R-18","校园"],"caption":"简介","cdate":"2025-01-30T02:02:13+00:00","text":"第一段\\n第二段","coverUrl":"https://i.pximg.net/cover.jpg","seriesId":"13184220","seriesTitle":"系列","seriesOrder":1,"isOriginal":true,"readingTime":79,"viewCount":15258,"bookmarkCount":1540}, isOwnWork: false } });
        </script></body></html>
        """
        let parsed = NovelParsers.parseWebviewNovel(html)
        #expect(parsed?.id == 23921424)
        #expect(parsed?.content == "第一段\n第二段")
        #expect(parsed?.title == "第一卷 日常篇")
        #expect(parsed?.userName == "以尘")
        #expect(parsed?.tags == ["R-18", "校园"])
        #expect(parsed?.seriesId == 13184220)
        #expect(parsed?.isOriginal == true)
        #expect(parsed?.bookmarkCount == 1540)
    }

    @Test func parseAppNovelsReadsSnakeCaseAndNextUrl() {
        let body = """
            {"next_url":"https://app-api.pixiv.net/v1/novel/recommended?offset=30",
             "novels":[{"id":"7","title":"猫","caption":"简介<br />第二行",
              "user":{"id":"9","name":"作者"},
              "image_urls":{"medium":"https://i.pximg.net/n.jpg"},
              "tags":[{"name":"猫","translated_name":"cat"}],
              "text_length":"1200","total_bookmarks":"34","total_view":"56",
              "create_date":"2026-12-22T10:00:00+09:00","is_original":true,
              "series":{"id":"3","title":"系列"},"seriesContentOrder":2,
              "readingTime":180,"xRestrict":2}]}
        """
        let batch = NovelParsers.parseAppNovels(body)
        #expect(batch.nextUrl == "https://app-api.pixiv.net/v1/novel/recommended?offset=30")
        let novel = batch.items.first
        #expect(novel?.id == 7)
        #expect(novel?.userName == "作者")
        #expect(novel?.userId == 9)
        #expect(novel?.description == "简介\n第二行")
        #expect(novel?.tags == ["猫"])
        #expect(novel?.tagTranslations["猫"] == "cat")
        #expect(novel?.textCount == 1200)
        #expect(novel?.bookmarkCount == 34)
        #expect(novel?.viewCount == 56)
        #expect(novel?.isOriginal == true)
        #expect(novel?.seriesId == 3)
        #expect(novel?.seriesTitle == "系列")
        #expect(novel?.seriesOrder == 2)
        #expect(novel?.xRestrict == 2)
    }

    @Test func parseUserNovelLibraryKeepsRequestedOrder() {
        let idsBody = #"{"body":{"novels":{"11":{},"2":{},"7":{}}}}"#
        #expect(NovelParsers.parseUserNovelIds(idsBody) == [11, 7, 2])
        let body = """
            {"body":{"works":{
              "2":{"id":"2","title":"二","userId":"9","tags":["猫"]},
              "7":{"id":"7","title":"七","userId":"9"}
            }}}
        """
        let novels = NovelParsers.parseUserNovels(body, ids: [7, 2, 9])
        #expect(novels.map(\.id) == [7, 2])
        #expect(novels.first?.title == "七")
    }

    @Test func parseDetailReturnsNullForEmptyBody() {
        #expect(NovelParsers.parseDetail("{}") == nil)
        #expect(NovelParsers.parseDetail("not json") == nil)
        #expect(NovelParsers.parseSearch("{}").isEmpty)
    }

    @Test func novelDetailParsesEmbeddedImagesFromBothMaps() throws {
        let json = """
        {"body":{
          "id":"123","title":"Novel","userName":"Author","userId":"456",
          "content":"[uploadedimage:111]\\n[插图1]\\n[pixivimage:987654-1]\\n",
          "textEmbeddedImages":{
            "111":{"novelImageId":"111","width":800,"height":600,
                   "urls":{"480mw":"https://i.example/111_480.jpg","1200x1200":"https://i.example/111.jpg"}}
          },
          "illusts":{
            "987654":{"width":1000,"height":500,
                      "images":{"medium":"https://i.example/987_medium.jpg","original":"https://i.example/987_original.jpg"}}
          }
        }}
        """
        let novel = try #require(NovelParsers.parseDetail(json))
        #expect(novel.embeddedImages["111"]?.displayUrl == "https://i.example/111_480.jpg")
        #expect(novel.embeddedImages["111"]?.originalUrl == "https://i.example/111.jpg")
        #expect(novel.embeddedImages["111"]?.width == 800)
        #expect(novel.embeddedImages["987654"]?.displayUrl == "https://i.example/987_medium.jpg")
        #expect(novel.embeddedImages["987654"]?.originalUrl == "https://i.example/987_original.jpg")
    }

    @Test func parseAppNovelsFallsBackWhenTopLevelIsNull() throws {
        let body = """
        {"novels":null,
         "next_url":null,
         "body":{
           "novels":[{"id":"8","title":"回退","user":{"id":"3","name":"作者"}}],
           "next_url":"https://app-api.pixiv.net/v1/novel/recommended?offset=30"
         }}
        """
        let batch = NovelParsers.parseAppNovels(body)
        #expect(batch.items.count == 1)
        #expect(batch.items.first?.id == 8)
        #expect(batch.nextUrl == "https://app-api.pixiv.net/v1/novel/recommended?offset=30")
    }
}

@Suite struct PixivOriginalTests {

    @Test func candidatesBuildOriginalUrlForEachFormat() {
        let master = "https://i.pximg.net/img-master/img/2026/02/08/09/04/02/140911578_p0_master1200.jpg"
        let urls = PixivOriginal.candidates(master, index: 0)
        #expect(urls == [
            "https://i.pximg.net/img-original/img/2026/02/08/09/04/02/140911578_p0.jpg",
            "https://i.pximg.net/img-original/img/2026/02/08/09/04/02/140911578_p0.png",
            "https://i.pximg.net/img-original/img/2026/02/08/09/04/02/140911578_p0.gif",
        ])
    }

    @Test func candidatesUseRequestedPageIndex() {
        let master = "https://i.pximg.net/img-master/img/2026/12/13/00/01/27/153163658_p0_master1200.jpg"
        let third = PixivOriginal.candidates(master, index: 3)
        #expect(third.allSatisfy { $0.hasSuffix("_p3.png") || $0.hasSuffix("_p3.jpg") || $0.hasSuffix("_p3.gif") })
    }

    @Test func candidatesFallBackToSourceWhenUnparsable() {
        #expect(PixivOriginal.candidates("https://example.com/a.jpg", index: 0) == ["https://example.com/a.jpg"])
        #expect(PixivOriginal.candidates("").isEmpty)
        #expect(PixivOriginal.guessedExtension("https://x/a.PNG") == "png")
        #expect(PixivOriginal.guessedExtension("https://x/a") == "jpg")
    }
}
