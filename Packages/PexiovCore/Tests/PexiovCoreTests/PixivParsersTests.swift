import Foundation
import Testing
@testable import PexiovCore

@Suite struct PixivParsersTests {

    @Test func parseRankingWebParsesContentsFields() {
        let body = """
            {"contents":[{"rank":1,"illust_id":123456,"title":"作品A","user_name":"画师A","user_id":42,
            "tags":["tag1","tag2"],"width":1200,"height":1600,"view_count":5000,
            "url":"https://i.pximg.net/c/240x480/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg",
            "bookmark_count":321}]}
        """
        let list = PixivParsers.parseRankingWeb(body)
        #expect(list.count == 1)
        let illust = list[0]
        #expect(illust.rank == 1)
        #expect(illust.id == 123456)
        #expect(illust.title == "作品A")
        #expect(illust.userName == "画师A")
        #expect(illust.userId == 42)
        #expect(illust.tags == ["tag1", "tag2"])
        #expect(illust.width == 1200)
        #expect(illust.height == 1600)
        #expect(illust.viewCount == 5000)
        #expect(illust.bookmarkCount == 321)
        #expect(illust.thumbUrl.hasPrefix("https://i.pximg.net/c/240x480/"))
    }

    @Test func parseRankingWebMissingOrBlankReturnsEmpty() {
        #expect(PixivParsers.parseRankingWeb("{}").isEmpty)
        #expect(PixivParsers.parseRankingWeb(#"{"contents":[]}"#).isEmpty)
        #expect(PixivParsers.parseRankingWeb("").isEmpty)
    }

    @Test func parseAppRankingParsesIllustsAndRanksByIndex() {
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
        #expect(list.count == 2)
        #expect(list[0].rank == 1)
        #expect(list[0].id == 1)
        #expect(list[0].title == "A")
        #expect(list[0].userName == "U")
        #expect(list[0].userId == 9)
        #expect(list[0].tags == ["t1", "t2"])
        #expect(list[0].viewCount == 12)
        #expect(list[0].thumbUrl == "https://i.pximg.net/m.jpg")
        #expect(list[0].bookmarkCount == 34)
        #expect(list[1].rank == 2)
        #expect(list[1].id == 2)
    }

    @Test func parseAppRankingMissingFieldsDefaultSafely() {
        let list = PixivParsers.parseAppRanking(#"{"illusts":[{"id":7,"title":"C"}]}"#)
        #expect(list.count == 1)
        let illust = list[0]
        #expect(illust.id == 7)
        #expect(illust.userName == "")
        #expect(illust.userId == 0)
        #expect(illust.tags.isEmpty)
        #expect(illust.thumbUrl == "")
        #expect(illust.viewCount == 0)
        #expect(illust.bookmarkCount == 0)
        #expect(PixivParsers.parseAppRanking("{}").isEmpty)
    }

    @Test func parseRecommendBatchExtractsNextUrlAndIllusts() {
        let body = """
            {"illusts":[{"id":11,"title":"R1","image_urls":{"medium":"https://i.pximg.net/r.jpg"}}],
             "next_url":"https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&offset=30"}
        """
        let batch = PixivParsers.parseRecommendBatch(body)
        #expect(batch.items.count == 1)
        #expect(batch.items[0].id == 11)
        #expect(batch.nextUrl == "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&offset=30")
    }

    @Test func parseRecommendBatchMissingOrBlankNextUrlMeansEnd() {
        #expect(PixivParsers.parseRecommendBatch(#"{"illusts":[]}"#).nextUrl == nil)
        #expect(PixivParsers.parseRecommendBatch(#"{"illusts":[],"next_url":null}"#).nextUrl == nil)
        #expect(PixivParsers.parseRecommendBatch(#"{"illusts":[],"next_url":""}"#).nextUrl == nil)
        #expect(PixivParsers.parseRecommendBatch("").nextUrl == nil)
    }

    @Test func parseWebSearchParsesIllustMangaDataAndDropsNullTags() {
        let body = """
            {"body":{"illustManga":{"data":[
              {"id":"777","title":"网页","userName":"作者","userId":"88","tags":["x",null,"y"],
               "width":100,"height":200,"url":"https://i.pximg.net/c/250x250_80_a2/img-master/x.jpg",
               "bookmarkCount":55}
            ]}}}
        """
        let list = PixivParsers.parseWebSearch(body)
        #expect(list.count == 1)
        let illust = list[0]
        #expect(illust.rank == 1)
        #expect(illust.id == 777)
        #expect(illust.title == "网页")
        #expect(illust.userName == "作者")
        #expect(illust.userId == 88)
        #expect(illust.tags == ["x", "y"])
        #expect(illust.viewCount == 0)
        #expect(illust.bookmarkCount == 55)
    }

    @Test func parseWebSearchMissingBodyReturnsEmpty() {
        #expect(PixivParsers.parseWebSearch("{}").isEmpty)
        #expect(PixivParsers.parseWebSearch(#"{"body":{}}"#).isEmpty)
    }

    @Test func parseWebIllustParsesObjectTagsAndThumb() {
        let body = """
            {"body":{"id":"555","title":"详情","userName":"作者","userId":"66",
             "tags":{"tags":[{"tag":"初音ミク"},{"tag":""}]},
             "width":1000,"height":1500,"viewCount":900,
             "urls":{"thumb":"https://i.pximg.net/t.jpg"},"bookmarkCount":77}}
        """
        let illust = PixivParsers.parseWebIllust(body)
        #expect(illust?.id == 555)
        #expect(illust?.rank == 1)
        #expect(illust?.title == "详情")
        #expect(illust?.userName == "作者")
        #expect(illust?.userId == 66)
        #expect(illust?.tags == ["初音ミク"])
        #expect(illust?.viewCount == 900)
        #expect(illust?.thumbUrl == "https://i.pximg.net/t.jpg")
        #expect(illust?.bookmarkCount == 77)
    }

    @Test func parseWebIllustMissingBodyOrZeroIdReturnsNil() {
        #expect(PixivParsers.parseWebIllust("{}") == nil)
        #expect(PixivParsers.parseWebIllust(#"{"error":true}"#) == nil)
        #expect(PixivParsers.parseWebIllust(#"{"body":{"id":"0","title":"x"}}"#) == nil)
        #expect(PixivParsers.parseWebIllust(#"{"body":{"title":"无 id"}}"#) == nil)
    }

    @Test func parseTrendingTagsParsesTagNames() {
        let body = #"{"trend_tags":[{"tag":"A","translated_name":"a"},{"tag":"B"}]}"#
        #expect(PixivParsers.parseTrendingTags(body) == ["A", "B"])
        #expect(PixivParsers.parseTrendingTags("{}").isEmpty)
    }

    @Test func parseUserPreviewsParsesUserFields() {
        let body = """
            {"user_previews":[{"user":{"id":5,"name":"画师",
             "profile_image_urls":{"px_170x170":"https://i.pximg.net/u.jpg"}}}]}
        """
        let users = PixivParsers.parseUserPreviews(body)
        #expect(users.count == 1)
        #expect(users[0].userId == 5)
        #expect(users[0].name == "画师")
        #expect(users[0].avatarUrl == "https://i.pximg.net/u.jpg")
        #expect(PixivParsers.parseUserPreviews("{}").isEmpty)
    }

    @Test func pixivUserCodableKeepsPreviewFields() throws {
        let user = PixivUser(
            userId: 1,
            name: "a",
            avatarUrl: "u",
            account: "acc",
            previews: [UserPreviewThumb(url: "p", rating: 2)],
            isFollowed: true
        )
        let decoded = try JSONDecoder().decode(PixivUser.self, from: JSONEncoder().encode(user))
        #expect(decoded == user)
        let legacy = try JSONDecoder().decode(
            PixivUser.self,
            from: Data(#"{"userId":2,"name":"b","avatarUrl":"v"}"#.utf8)
        )
        #expect(legacy.userId == 2)
        #expect(legacy.previews.isEmpty)
        #expect(legacy.isFollowed == nil)
    }

    @Test func parseTrendingTagPreviewsUsesLargestImageAndRating() {
        let body = """
            {"trend_tags":[
              {"tag":"猫","illust":{"x_restrict":1,
                "image_urls":{"px_170":"https://i.pximg.net/s.jpg",
                             "px_540":"https://i.pximg.net/l.jpg"}}},
              {"tag":"犬","novel":{"image_urls":{"px_360":"https://i.pximg.net/n.jpg"}}},
              {"tag":"鳥","manga":{}}
            ]}
        """
        let previews = PixivParsers.parseTrendingTagPreviews(body)
        #expect(previews.map(\.tag) == ["猫", "犬", "鳥"])
        #expect(previews[0].thumbUrl == "https://i.pximg.net/l.jpg")
        #expect(previews[0].rating == 1)
        #expect(previews[1].thumbUrl == "https://i.pximg.net/n.jpg")
        #expect(previews[2].thumbUrl == "")
        #expect(PixivParsers.parseTrendingTags(body) == ["猫", "犬", "鳥"])
    }

    @Test func parseRecommendedUsersReadsPreviewsAndFollowState() {
        let body = """
            {"next_url":"https://app-api.pixiv.net/v1/user/recommended?offset=30",
             "user_previews":[
              {"user":{"id":5,"name":"画师","account":"artist","is_followed":true,
                "profile_image_urls":{"medium":"https://i.pximg.net/u.jpg"}},
               "illusts":[{"id":1,"x_restrict":0,
                 "image_urls":{"medium":"https://i.pximg.net/i1.jpg"}},
                 {"id":2,"xRestrict":1,
                 "image_urls":{"square_medium":"https://i.pximg.net/i2.jpg"}}],
               "novels":[{"id":3,"image_urls":{"medium":"https://i.pximg.net/n1.jpg"}}]}
             ]}
        """
        let batch = PixivParsers.parseRecommendedUsers(body)
        #expect(batch.nextUrl == "https://app-api.pixiv.net/v1/user/recommended?offset=30")
        #expect(batch.items.count == 1)
        let user = batch.items[0]
        #expect(user.userId == 5)
        #expect(user.account == "artist")
        #expect(user.isFollowed == true)
        #expect(user.avatarUrl == "https://i.pximg.net/u.jpg")
        #expect(user.previews.map(\.url) == [
            "https://i.pximg.net/i1.jpg",
            "https://i.pximg.net/i2.jpg",
            "https://i.pximg.net/n1.jpg",
        ])
        #expect(user.previews.map(\.rating) == [0, 1, 0])
    }

    @Test func parseUserAvatarParsesBodyImage() {
        #expect(PixivParsers.parseUserAvatar(#"{"body":{"image":"https://i.pximg.net/av.jpg"}}"#) == "https://i.pximg.net/av.jpg")
        #expect(PixivParsers.parseUserAvatar(#"{"body":{}}"#) == "")
        #expect(PixivParsers.parseUserAvatar("{}") == "")
    }

    @Test func parseUserProfileParsesFields() {
        let body = """
            {"body":{"userId":"42","name":"画师","image":"https://i.pximg.net/u.jpg",
             "comment":"第一行\\r\\n第二行  ","isFollowed":true,"following":12,"illusts":34}}
        """
        let profile = PixivParsers.parseUserProfile(body)
        #expect(profile?.userId == 42)
        #expect(profile?.name == "画师")
        #expect(profile?.avatarUrl == "https://i.pximg.net/u.jpg")
        #expect(profile?.comment == "第一行\n第二行")
        #expect(profile?.isFollowed == true)
        #expect(profile?.following == 12)
        #expect(profile?.illustCount == 34)
        #expect(PixivParsers.parseUserProfile("{}") == nil)
    }

    @Test func parseAppIllustsKeepsMangaTypeAndPageCount() {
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
        #expect(items.count == 2)
        #expect(items[0].isManga)
        #expect(items[0].pageCount == 6)
        #expect(items[0].pageLabel == "6P")
        #expect(!items[1].isManga)
        #expect(items[1].pageLabel == nil)
    }

    @Test func parseRankingWebAcceptsStringPageCount() {
        let body = """
            {"contents":[
              {"rank":1,"illust_id":3,"title":"t","user_name":"u","user_id":1,"tags":[],
               "width":800,"height":1200,"view_count":0,"illust_type":1,"illust_page_count":"12",
               "url":"https://i.pximg.net/c/240x480/img-master/c_p0_master1200.jpg","bookmark_count":5}
            ]}
        """
        let items = PixivParsers.parseRankingWeb(body)
        #expect(items.count == 1)
        #expect(items[0].type == 1)
        #expect(items[0].pageCount == 12)
        #expect(items[0].pageLabel == "12P")
    }

    @Test func parseUserWorkIdsExcludesCurrentAndSortsDescending() {
        let body = """
            {"body":{"illusts":{"100":{},"300":{},"200":{},"bad":{}}}}
        """
        #expect(PixivParsers.parseUserWorkIds(body, excludeId: 200, limit: 2) == [300, 100])
        #expect(PixivParsers.parseUserWorkIds(body) == [300, 200, 100])
        #expect(PixivParsers.parseUserWorkIds("{}") == [])
        #expect(PixivParsers.parseUserWorkIds("not json") == [])
    }

    @Test func parseUserWorksParsesWorksAndUpgradesThumb() {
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
        #expect(works.count == 2)
        #expect(works.map(\.id) == [102, 101])
        #expect(works[1].title == "A")
        #expect(works[1].userId == 7)
        #expect(works[1].type == 1)
        #expect(works[1].pageCount == 4)
        #expect(works[1].xRestrict == 1)
        #expect(works[1].aiType == 2)
        #expect(works[1].tags == ["猫", "女の子", "old"])
        #expect(works[1].thumbUrl == "https://i.pximg.net/c/540x540_70/img-master/101_p0_square1200.jpg")
        #expect(works[0].pageCount == 1)
        #expect(PixivParsers.parseUserWorks(body, limit: 1).map(\.id) == [102])
        #expect(PixivParsers.parseUserWorks("{}") == [])
    }

    @Test func parseIsFollowingReadsBooleanFieldStrictly() {
        #expect(PixivParsers.parseIsFollowing(#"{"is_followed":true}"#) == true)
        #expect(PixivParsers.parseIsFollowing(#"{ "user_id": "42", "is_followed": false }"#) == false)
        #expect(PixivParsers.parseIsFollowing(#"{"is_followed":null}"#) == nil)
        #expect(PixivParsers.parseIsFollowing(#"{"is_followed":"true"}"#) == nil)
        #expect(PixivParsers.parseIsFollowing(#"{}"#) == nil)
        #expect(PixivParsers.parseIsFollowing("not json") == nil)
        #expect(PixivParsers.parseIsFollowing("[]") == nil)
    }
}
