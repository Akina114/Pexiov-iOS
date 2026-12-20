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
               "createDate":"2026-12-16T12:40:41+09:00","isOriginal":true}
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
        #expect(novel.charLabel == "5613 字")
        #expect(novel.isOriginal)
    }

    @Test func parseDetailReadsContentAndSeries() {
        let body = """
            {"body":{"id":"29900720","title":"可怕的发情期！","userName":"作者","userId":"111",
              "description":"说明<br />文字","content":"正文第一段\\n\\n正文第二段",
              "characterCount":5613,"readingTime":841,"bookmarkCount":7,"viewCount":1234,
              "url":"https://i.pximg.net/c/600x600/novel-cover-master/a_master1200.jpg",
              "tags":{"tags":[{"tag":"纯爱"},{"tag":"猫耳"}]},
              "seriesNavData":{"seriesId":16767031,"title":"系列名","order":4}}}
        """
        let novel = NovelParsers.parseDetail(body)
        #expect(novel != nil)
        #expect(novel?.content == "正文第一段\n\n正文第二段")
        #expect(novel?.characterCount == 5613)
        #expect(novel?.readMinutes == 14)
        #expect(novel?.tags == ["纯爱", "猫耳"])
        #expect(novel?.seriesId == 16767031)
        #expect(novel?.seriesTitle == "系列名")
        #expect(novel?.seriesOrder == 4)
        #expect(novel?.description == "说明\n文字")
    }

    @Test func parseDetailReturnsNullForEmptyBody() {
        #expect(NovelParsers.parseDetail("{}") == nil)
        #expect(NovelParsers.parseDetail("not json") == nil)
        #expect(NovelParsers.parseSearch("{}").isEmpty)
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
