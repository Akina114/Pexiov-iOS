import XCTest
@testable import PexiovCore

/// PixivParsers 的纯单测：各接口字段口径 + 缺字段兜底（对照原项目 PixivParsersTest.kt）。
final class PixivParsersTests: XCTestCase {

    // ── parseRankingWeb ───────────────────────────────────────────────────

    func testParseRankingWebParsesContentsFields() {
        let body = """
            {"contents":[{"rank":1,"illust_id":123456,"title":"作品A","user_name":"画师A","user_id":42,
            "tags":["tag1","tag2"],"width":1200,"height":1600,"view_count":5000,
            "url":"https://i.pximg.net/c/240x480/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg",
            "bookmark_count":321}]}
        """
        let list = PixivParsers.parseRankingWeb(body)
        XCTAssertEqual(list.count, 1)
        let illust = list[0]
        XCTAssertEqual(illust.rank, 1)
        XCTAssertEqual(illust.id, 123456)
        XCTAssertEqual(illust.title, "作品A")
        XCTAssertEqual(illust.userName, "画师A")
        XCTAssertEqual(illust.userId, 42)
        XCTAssertEqual(illust.tags, ["tag1", "tag2"])
        XCTAssertEqual(illust.width, 1200)
        XCTAssertEqual(illust.height, 1600)
        XCTAssertEqual(illust.viewCount, 5000)
        XCTAssertEqual(illust.bookmarkCount, 321)
        XCTAssertTrue(illust.thumbUrl.hasPrefix("https://i.pximg.net/c/240x480/"))
    }

    func testParseRankingWebMissingOrBlankReturnsEmpty() {
        XCTAssertTrue(PixivParsers.parseRankingWeb("{}").isEmpty)
        XCTAssertTrue(PixivParsers.parseRankingWeb(#"{"contents":[]}"#).isEmpty)
        XCTAssertTrue(PixivParsers.parseRankingWeb("").isEmpty)
    }

    // ── parseAppRanking ───────────────────────────────────────────────────

    func testParseAppRankingParsesIllustsAndRanksByIndex() {
        let body = """
            {"illusts":[
              {"id":1,"title":"A","user":{"name":"U","id":9},"tags":[{"name":"t1"},{"name":"t2"}],
               "width":800,"height":600,"total_view":12,"image_urls":{"medium":"https://i.pximg.net/m.jpg"},
               "total_bookmarks":34},
              {"id":2,"title":"B","user":{"name":"V","id":10},"tags":[],"width":1,"height":1,
               "total_view":0,"image_urls":{"medium":"https://i.pximg.net/n.jpg"},"total_bookmarks":0}
            ]}
        """
        let list = PixivParsers.parseAppRanking(body)
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list[0].rank, 1)
        XCTAssertEqual(list[0].id, 1)
        XCTAssertEqual(list[0].title, "A")
        XCTAssertEqual(list[0].userName, "U")
        XCTAssertEqual(list[0].userId, 9)
        XCTAssertEqual(list[0].tags, ["t1", "t2"])
        XCTAssertEqual(list[0].viewCount, 12)
        XCTAssertEqual(list[0].thumbUrl, "https://i.pximg.net/m.jpg")
        XCTAssertEqual(list[0].bookmarkCount, 34)
        XCTAssertEqual(list[1].rank, 2)
        XCTAssertEqual(list[1].id, 2)
    }

    func testParseAppRankingMissingFieldsDefaultSafely() {
        let list = PixivParsers.parseAppRanking(#"{"illusts":[{"id":7,"title":"C"}]}"#)
        XCTAssertEqual(list.count, 1)
        let illust = list[0]
        XCTAssertEqual(illust.id, 7)
        XCTAssertEqual(illust.userName, "")
        XCTAssertEqual(illust.userId, 0)
        XCTAssertTrue(illust.tags.isEmpty)
        XCTAssertEqual(illust.thumbUrl, "")
        XCTAssertEqual(illust.viewCount, 0)
        XCTAssertEqual(illust.bookmarkCount, 0)
        XCTAssertTrue(PixivParsers.parseAppRanking("{}").isEmpty)
    }

    func testParseRecommendBatchExtractsNextUrlAndIllusts() {
        let body = """
            {"illusts":[{"id":11,"title":"R1","image_urls":{"medium":"https://i.pximg.net/r.jpg"}}],
             "next_url":"https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&offset=30"}
        """
        let batch = PixivParsers.parseRecommendBatch(body)
        XCTAssertEqual(batch.items.count, 1)
        XCTAssertEqual(batch.items[0].id, 11)
        XCTAssertEqual(
            batch.nextUrl,
            "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&offset=30"
        )
    }

    func testParseRecommendBatchMissingOrBlankNextUrlMeansEnd() {
        XCTAssertNil(PixivParsers.parseRecommendBatch(#"{"illusts":[]}"#).nextUrl)
        XCTAssertNil(PixivParsers.parseRecommendBatch(#"{"illusts":[],"next_url":null}"#).nextUrl)
        XCTAssertNil(PixivParsers.parseRecommendBatch(#"{"illusts":[],"next_url":""}"#).nextUrl)
        XCTAssertNil(PixivParsers.parseRecommendBatch("").nextUrl)
    }

    // ── parseWebSearch ────────────────────────────────────────────────────

    func testParseWebSearchParsesIllustMangaDataAndDropsNullTags() {
        let body = """
            {"body":{"illustManga":{"data":[
              {"id":"777","title":"网页","userName":"作者","userId":"88","tags":["x",null,"y"],
               "width":100,"height":200,"url":"https://i.pximg.net/c/250x250_80_a2/img-master/x.jpg",
               "bookmarkCount":55}
            ]}}}
        """
        let list = PixivParsers.parseWebSearch(body)
        XCTAssertEqual(list.count, 1)
        let illust = list[0]
        XCTAssertEqual(illust.rank, 1)
        XCTAssertEqual(illust.id, 777)
        XCTAssertEqual(illust.title, "网页")
        XCTAssertEqual(illust.userName, "作者")
        XCTAssertEqual(illust.userId, 88)
        XCTAssertEqual(illust.tags, ["x", "y"])
        XCTAssertEqual(illust.viewCount, 0)
        XCTAssertEqual(illust.bookmarkCount, 55)
    }

    func testParseWebSearchMissingBodyReturnsEmpty() {
        XCTAssertTrue(PixivParsers.parseWebSearch("{}").isEmpty)
        XCTAssertTrue(PixivParsers.parseWebSearch(#"{"body":{}}"#).isEmpty)
    }

    // ── parseWebIllust ────────────────────────────────────────────────────

    func testParseWebIllustParsesObjectTagsAndThumb() {
        let body = """
            {"body":{"id":"555","title":"详情","userName":"作者","userId":"66",
             "tags":{"tags":[{"tag":"初音ミク"},{"tag":""}]},
             "width":1000,"height":1500,"viewCount":900,
             "urls":{"thumb":"https://i.pximg.net/t.jpg"},"bookmarkCount":77}}
        """
        let illust = PixivParsers.parseWebIllust(body)
        XCTAssertNotNil(illust)
        XCTAssertEqual(illust?.id, 555)
        XCTAssertEqual(illust?.rank, 1)
        XCTAssertEqual(illust?.title, "详情")
        XCTAssertEqual(illust?.userName, "作者")
        XCTAssertEqual(illust?.userId, 66)
        XCTAssertEqual(illust?.tags, ["初音ミク"])
        XCTAssertEqual(illust?.viewCount, 900)
        XCTAssertEqual(illust?.thumbUrl, "https://i.pximg.net/t.jpg")
        XCTAssertEqual(illust?.bookmarkCount, 77)
    }

    func testParseWebIllustMissingBodyOrZeroIdReturnsNil() {
        XCTAssertNil(PixivParsers.parseWebIllust("{}"))
        XCTAssertNil(PixivParsers.parseWebIllust(#"{"error":true}"#))
        XCTAssertNil(PixivParsers.parseWebIllust(#"{"body":{"id":"0","title":"x"}}"#))
        XCTAssertNil(PixivParsers.parseWebIllust(#"{"body":{"title":"无 id"}}"#))
    }

    // ── 标签 / 用户 / 头像 ─────────────────────────────────────────────────

    func testParseTrendingTagsParsesTagNames() {
        let body = #"{"trend_tags":[{"tag":"A","translated_name":"a"},{"tag":"B"}]}"#
        XCTAssertEqual(PixivParsers.parseTrendingTags(body), ["A", "B"])
        XCTAssertTrue(PixivParsers.parseTrendingTags("{}").isEmpty)
    }

    func testParseUserPreviewsParsesUserFields() {
        let body = """
            {"user_previews":[{"user":{"id":5,"name":"画师",
             "profile_image_urls":{"px_170x170":"https://i.pximg.net/u.jpg"}}}]}
        """
        let users = PixivParsers.parseUserPreviews(body)
        XCTAssertEqual(users.count, 1)
        XCTAssertEqual(users[0].userId, 5)
        XCTAssertEqual(users[0].name, "画师")
        XCTAssertEqual(users[0].avatarUrl, "https://i.pximg.net/u.jpg")
        XCTAssertTrue(PixivParsers.parseUserPreviews("{}").isEmpty)
    }

    func testParseUserAvatarParsesBodyImage() {
        XCTAssertEqual(
            PixivParsers.parseUserAvatar(#"{"body":{"image":"https://i.pximg.net/av.jpg"}}"#),
            "https://i.pximg.net/av.jpg"
        )
        XCTAssertEqual(PixivParsers.parseUserAvatar(#"{"body":{}}"#), "")
        XCTAssertEqual(PixivParsers.parseUserAvatar("{}"), "")
    }

    func testParseUserProfileParsesFields() {
        let body = """
            {"body":{"userId":"42","name":"画师","image":"https://i.pximg.net/u.jpg",
             "comment":"第一行\\r\\n第二行  ","isFollowed":true,"following":12,"illusts":34}}
        """
        let profile = PixivParsers.parseUserProfile(body)
        XCTAssertEqual(profile?.userId, 42)
        XCTAssertEqual(profile?.name, "画师")
        XCTAssertEqual(profile?.avatarUrl, "https://i.pximg.net/u.jpg")
        XCTAssertEqual(profile?.comment, "第一行\n第二行")
        XCTAssertEqual(profile?.isFollowed, true)
        XCTAssertEqual(profile?.following, 12)
        XCTAssertEqual(profile?.illustCount, 34)
        XCTAssertNil(PixivParsers.parseUserProfile("{}"))
    }

    func testParseAppIllustsKeepsMangaTypeAndPageCount() {
        let body = """
            {"illusts":[
              {"id":1,"title":"manga","illustType":1,"pageCount":6,"width":800,"height":1200,
               "total_view":10,"total_bookmarks":20,"user":{"id":9,"name":"u"},
               "image_urls":{"medium":"https://i.pximg.net/c/540x540/img-master/a_p0_master1200.jpg"}},
              {"id":2,"title":"illust","illustType":0,"pageCount":1,"width":800,"height":1200,
               "total_view":1,"total_bookmarks":2,"user":{"id":9,"name":"u"},
               "image_urls":{"medium":"https://i.pximg.net/c/540x540/img-master/b_p0_master1200.jpg"}}
            ]}
        """
        let items = PixivParsers.parseAppRanking(body)
        XCTAssertEqual(items.count, 2)
        XCTAssertTrue(items[0].isManga)
        XCTAssertEqual(items[0].pageCount, 6)
        XCTAssertEqual(items[0].pageLabel, "6P")
        XCTAssertFalse(items[1].isManga)
        XCTAssertNil(items[1].pageLabel)
    }

    func testParseRankingWebAcceptsStringPageCount() {
        let body = """
            {"contents":[
              {"rank":1,"illust_id":3,"title":"t","user_name":"u","user_id":1,"tags":[],
               "width":800,"height":1200,"view_count":0,"illust_type":1,"illust_page_count":"12",
               "url":"https://i.pximg.net/c/240x480/img-master/c_p0_master1200.jpg","bookmark_count":5}
            ]}
        """
        let items = PixivParsers.parseRankingWeb(body)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].type, 1)
        XCTAssertEqual(items[0].pageCount, 12)
        XCTAssertEqual(items[0].pageLabel, "12P")
    }

    func testParseUserWorkIdsExcludesCurrentAndSortsDescending() {
        let body = """
            {"body":{"illusts":{"100":{},"300":{},"200":{},"bad":{}}}}
        """
        XCTAssertEqual(PixivParsers.parseUserWorkIds(body, excludeId: 200, limit: 2), [300, 100])
        XCTAssertEqual(PixivParsers.parseUserWorkIds(body), [300, 200, 100])
        XCTAssertEqual(PixivParsers.parseUserWorkIds("{}"), [])
        XCTAssertEqual(PixivParsers.parseUserWorkIds("not json"), [])
    }

    func testParseUserWorksParsesWorksAndUpgradesThumb() {
        let body = """
            {"body":{"works":{
              "101":{"id":"101","title":"A","userName":"u","userId":"7","illustType":1,"pageCount":"4","xRestrict":1,"aiType":2,
                     "url":"https://i.pximg.net/c/250x250_80_a2/img-master/101_p0_square1200.jpg",
                     "tags":["猫",{"name":"女の子"},{"tag":"old"}]},
              "102":{"id":"102","title":"B","userName":"u","url":"https://i.pximg.net/c/250x250_80_a2/img-master/102_p0_square1200.jpg","tags":[]},
              "103":{"id":"103","title":"no url"}
            }}}
        """
        let works = PixivParsers.parseUserWorks(body)
        XCTAssertEqual(works.count, 2)
        XCTAssertEqual(works.map(\.id), [102, 101])
        XCTAssertEqual(works[1].title, "A")
        XCTAssertEqual(works[1].userId, 7)
        XCTAssertEqual(works[1].type, 1)
        XCTAssertEqual(works[1].pageCount, 4)
        XCTAssertEqual(works[1].xRestrict, 1)
        XCTAssertEqual(works[1].aiType, 2)
        XCTAssertEqual(works[1].tags, ["猫", "女の子", "old"])
        XCTAssertEqual(works[1].thumbUrl, "https://i.pximg.net/c/540x540_70/img-master/101_p0_square1200.jpg")
        XCTAssertEqual(works[0].pageCount, 1)
        XCTAssertEqual(PixivParsers.parseUserWorks(body, limit: 1).map(\.id), [102])
        XCTAssertEqual(PixivParsers.parseUserWorks("{}"), [])
    }
}
