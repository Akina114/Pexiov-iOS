import Foundation
import Testing
@testable import PexiovCore

@Suite struct FanboxTests {

    @Test func linkParsingRecognizesNativePagesAndRejectsPlansAndResources() {
        #expect(FanboxLink.parse("https://www.fanbox.cc/@fanbox") == .creator("fanbox"))
        #expect(FanboxLink.parse("https://www.fanbox.cc/@artist/posts/12345") == .post(creatorId: "artist", postId: "12345"))
        #expect(FanboxLink.parse("https://fanbox.cc/@someone/") == .creator("someone"))
        #expect(FanboxLink.parse("https://www.fanbox.cc/posts/13142712") == .post(creatorId: "", postId: "13142712"))
        #expect(FanboxLink.parse("https://www.fanbox.cc/tags/%E7%8C%AB") == .tag("猫"))
        #expect(FanboxLink.parse("https://www.fanbox.cc/search?q=%E7%8C%AB") == .search("猫"))
        #expect(FanboxLink.parse("https://old.fanbox.cc/") == .creator("old"))
        #expect(FanboxLink.parse("https://old.fanbox.cc/posts/77") == .post(creatorId: "old", postId: "77"))

        #expect(FanboxLink.parse("https://www.fanbox.cc/") == nil)
        #expect(FanboxLink.parse("https://www.fanbox.cc/@abc/plans") == nil)
        #expect(FanboxLink.parse("https://www.fanbox.cc/@abc/plans/109474") == nil)
        #expect(FanboxLink.parse("https://downloads.fanbox.cc/images/post/1/a.jpeg") == nil)
        #expect(FanboxLink.parse("https://downloads.fanbox.cc/files/1.zip") == nil)
        #expect(FanboxLink.parse("https://evil.fanbox.cc.example.com/@a") == nil)
    }

    @Test func apiUrlsUseExpectedShapesAndSafeCursors() {
        #expect(FanboxUrls.creator("fanbox") == "https://api.fanbox.cc/creator.get?creatorId=fanbox")
        #expect(FanboxUrls.recommendedCreators(limit: 12) == "https://api.fanbox.cc/creator.listRecommended?limit=12")
        #expect(FanboxUrls.officialPosts(limit: 5) == "https://api.fanbox.cc/post.getOfficial?limit=5")
        #expect(FanboxUrls.searchCreators(query: "猫", page: 2) == "https://api.fanbox.cc/creator.search?q=%E7%8C%AB&page=2")
        #expect(FanboxUrls.searchTags(query: "猫") == "https://api.fanbox.cc/tag.search?q=%E7%8C%AB")
        #expect(FanboxUrls.featuredTags(creatorId: "abc") == "https://api.fanbox.cc/tag.getFeatured?creatorId=abc")
        #expect(FanboxUrls.plans(creatorId: "abc") == "https://api.fanbox.cc/plan.listCreator?creatorId=abc")
        #expect(FanboxUrls.creatorPostPages(creatorId: "abc", sort: "newest") == "https://api.fanbox.cc/post.paginateCreator?creatorId=abc&sort=newest")
        #expect(FanboxUrls.creatorPosts(creatorId: "abc", limit: 10, sort: "oldest", withPinned: true)
            == "https://api.fanbox.cc/post.listCreator?creatorId=abc&limit=10&sort=oldest&withPinned=true")
        #expect(FanboxUrls.taggedPosts(tag: "猫") == "https://api.fanbox.cc/post.listTagged?tag=%E7%8C%AB&limit=20")
        #expect(FanboxUrls.post("999") == "https://api.fanbox.cc/post.info?postId=999")
        #expect(FanboxUrls.creatorsByIds([1, 2])
            == "https://api.fanbox.cc/creator.listByIds?creatorUserIds%5B%5D=1&creatorUserIds%5B%5D=2")

        #expect(FanboxUrls.nextCreatorPage("https://api.fanbox.cc/post.listCreator?creatorId=abc&firstId=1")
            == "https://api.fanbox.cc/post.listCreator?creatorId=abc&firstId=1")
        #expect(FanboxUrls.nextCreatorPage("https://evil.example/post.listCreator?x=1") == nil)
        #expect(FanboxUrls.nextTagged("https://api.fanbox.cc/post.listTagged?tag=x&page=2")
            == "https://api.fanbox.cc/post.listTagged?tag=x&page=2")
        #expect(FanboxUrls.nextTagged("https://api.fanbox.cc/creator.get?x=1") == nil)
    }

    @Test func parsesCreatorsPostsDetailAndCollections() throws {
        let creators = """
        {"body":{"count":2,"nextPage":2,"creators":[
          {"creatorId":"alpha","user":{"name":"Alpha","iconUrl":"https://i.example/a.jpg"},
           "description":"desc","coverImageUrl":"https://i.example/c.jpg","category":"illustrations",
           "profileLinks":["https://x.example/a"]},
          {"user":{"creatorId":"beta","name":"Beta"}}
        ]}}
        """
        let creatorPage = try #require(FanboxParsers.parseCreatorSearch(Data(creators.utf8)))
        #expect(creatorPage.items.count == 2)
        #expect(creatorPage.nextPage == 2)
        #expect(creatorPage.items[0].creatorId == "alpha")
        #expect(creatorPage.items[0].category == "illustrations")
        #expect(creatorPage.items[0].profileLinks == ["https://x.example/a"])
        #expect(creatorPage.items[1].creatorId == "beta")

        let byIds = """
        {"body":[
          {"creatorId":"alpha","user":{"name":"Alpha"}},
          {"user":{"creatorId":"beta","name":"Beta"}}
        ]}
        """
        let list = FanboxParsers.parseCreatorsByIds(Data(byIds.utf8))
        #expect(list.map(\.creatorId) == ["alpha", "beta"])

        let postList = """
        {"body":{"posts":[
          {"id":"p1","creatorId":"alpha","title":"Post","excerpt":"ex","publishedDatetime":"2026-01-02T03:04:05+09:00",
           "feeRequired":500,"isRestricted":true,"tags":[{"name":"tag"}],"isPinned":true,
           "user":{"name":"Alpha","iconUrl":"https://i.example/a.jpg"},
           "cover":{"url":"https://i.example/cover.jpg"}},
          {"postId":"p2","title":"","feeRequired":0}
        ],"nextUrl":"https://api.fanbox.cc/post.listCreator?creatorId=alpha&firstId=9","count":42}}
        """
        let page = try #require(FanboxParsers.parsePostList(Data(postList.utf8)))
        #expect(page.count == 42)
        #expect(page.nextUrl?.contains("firstId=9") == true)
        #expect(page.items.count == 2)
        #expect(page.items[0].id == "p1")
        #expect(page.items[0].coverImageUrl == "https://i.example/cover.jpg")
        #expect(page.items[0].tags == ["tag"])
        #expect(page.items[0].isPinned)
        #expect(page.items[1].id == "p2")
        #expect(page.items[1].title.isEmpty)
        #expect(!page.items[1].displayTitle.isEmpty)

        let detail = """
        {"body":{"post":{
          "id":"p1","creatorId":"alpha","title":"Title","coverImageUrl":"https://i.example/cover.jpg",
          "publishedDatetime":"2026-01-02T03:04:05+09:00","feeRequired":500,"isRestricted":true,
          "tags":["tag"],"likeCount":3,"commentCount":4,
          "prevPost":{"id":"p0","title":"Prev","publishedDatetime":"2026-01-01T00:00:00+09:00"},
          "nextPost":{"id":"p2","title":"Next"},
          "user":{"name":"Alpha","iconUrl":"https://i.example/a.jpg"},
          "body":{"blocks":[
            {"type":"image","imageId":"img1"},
            {"type":"file","fileId":"f1"},
            {"type":"url_embed","urlEmbedId":"e1"},
            {"type":"paragraph","text":"hello"}
          ],"imageMap":{"img1":{"originalUrl":"https://downloads.fanbox.cc/a.jpg","width":1200,"height":800}},
             "fileMap":{"f1":{"url":"https://downloads.fanbox.cc/f.zip","name":"f.zip","size":2048}},
             "urlEmbedMap":{"e1":{"type":"fanbox.post","postInfo":{"id":"p9","title":"Quoted"}}}}
        }}}
        """
        let parsed = try #require(FanboxParsers.parsePostDetail(Data(detail.utf8)))
        #expect(parsed.id == "p1")
        #expect(parsed.blocks.map(\.type) == ["image", "file", "url_embed", "paragraph"])
        #expect(parsed.images["img1"]?.url == "https://downloads.fanbox.cc/a.jpg")
        #expect(parsed.images["img1"]?.width == 1200)
        #expect(parsed.files["f1"]?.name == "f.zip")
        #expect(parsed.files["f1"]?.size == 2048)
        #expect(parsed.embeds["e1"]?.postId == "p9")
        #expect(parsed.embeds["e1"]?.postTitle == "Quoted")
        #expect(parsed.prevPost?.id == "p0")
        #expect(parsed.nextPost?.id == "p2")
        #expect(parsed.authorName == "Alpha")

        let plans = """
        {"body":{"plans":[{"id":"1","title":"Plan","fee":300,"description":"d"},{"planId":"2","fee":500}]}}
        """
        let parsedPlans = FanboxParsers.parsePlans(Data(plans.utf8))
        #expect(parsedPlans.map(\.id) == ["1", "2"])
        #expect(parsedPlans[0].fee == 300)
        #expect(parsedPlans[1].title.isEmpty)
        #expect(parsedPlans[1].displayTitle.contains("#2"))

        let tags = """
        {"body":{"featuredTags":[{"tag":"猫","count":5,"coverImageUrl":"https://i.example/t.jpg"}]}}
        """
        let featured = FanboxParsers.parseFeaturedTags(Data(tags.utf8))
        #expect(featured.map(\.tag) == ["猫"])
        #expect(featured[0].count == 5)

        let tagCounts = """
        {"body":[{"value":"猫","count":12},{"tag":"犬","count":3}]}
        """
        let counts = FanboxParsers.parseTagCounts(Data(tagCounts.utf8))
        #expect(counts.map(\.value) == ["猫", "犬"])

        let pages = """
        {"body":{"pageUrls":[
          "https://api.fanbox.cc/post.listCreator?creatorId=abc&firstId=1",
          "https://evil.example/x",
          "https://api.fanbox.cc/post.listCreator?creatorId=abc&firstId=2"
        ]}}
        """
        let urls = FanboxParsers.parseCreatorPostPages(Data(pages.utf8))
        #expect(urls.count == 2)
        #expect(urls.allSatisfy { $0.hasPrefix("https://api.fanbox.cc/post.listCreator?") })
    }

    @Test func linkAndCursorBoundariesRejectAmbiguousOrUnsafeForms() {
        #expect(FanboxLink.parse("https://a.b.fanbox.cc/@evil") == nil)
        #expect(FanboxLink.parse("https://creator.fanbox.cc/plans") == nil)
        #expect(FanboxLink.parse("https://creator.fanbox.cc/plan/123") == nil)
        #expect(FanboxLink.parse("https://www.fanbox.cc/posts/%EF%BC%91%EF%BC%92") == nil)
        #expect(FanboxLink.parse("https://www.fanbox.cc/posts/12-3") == nil)
        #expect(FanboxLink.parse("https://www.fanbox.cc/posts/abc") == nil)
        #expect(FanboxLink.parse("https://www.fanbox.cc/@abc/posts") == nil)
        #expect(FanboxLink.parse("http://www.fanbox.cc/@abc") == nil)

        let encoded = FanboxUrls.creatorPostPages(creatorId: "abc", sort: "newest&x=1")
        #expect(encoded == "https://api.fanbox.cc/post.paginateCreator?creatorId=abc&sort=newest%26x%3D1")
        let encodedPosts = FanboxUrls.creatorPosts(creatorId: "abc", limit: 1, sort: "oldest&x=1")
        #expect(encodedPosts.contains("sort=oldest%26x%3D1"))
        #expect(FanboxUrls.nextCreatorPage("https://api.fanbox.cc/post.listCreator/extra?x=1") == nil)
        #expect(FanboxUrls.nextCreatorPage("https://api.fanbox.cc:443/post.listCreator?x=1") == nil)
        #expect(FanboxUrls.nextTagged("http://api.fanbox.cc/post.listTagged?x=1") == nil)
        #expect(FanboxUrls.nextTagged("https://evil.example/post.listTagged?x=1") == nil)
    }

    @Test func parsersRejectEmptyNullAndUnsafeValues() throws {
        #expect(FanboxParsers.parseCreator(Data("{}".utf8)) == nil)
        #expect(FanboxParsers.parseCreator(Data(#"{"body":null}"#.utf8)) == nil)
        let missingId = #"{"body":{"user":{"name":"OnlyName"}}}"#
        #expect(FanboxParsers.parseCreator(Data(missingId.utf8)) == nil)
        #expect(FanboxParsers.parsePostList(Data(#"{"body":null}"#.utf8)) == nil)
        #expect(FanboxParsers.parsePostDetail(Data("null".utf8)) == nil)
        #expect(FanboxParsers.parseFeaturedTags(Data(#"{"body":null}"#.utf8)).isEmpty)
        #expect(FanboxParsers.parsePlans(Data("{}".utf8)).isEmpty)
        #expect(FanboxParsers.parseTagCounts(Data("not json".utf8)).isEmpty)

        let detail = """
        {"body":{"post":{"id":"p1","creatorId":"alpha","title":"T",
          "isRestricted":1,"isPinned":1,
          "body":{"blocks":[],
            "imageMap":{
              "good":{"originalUrl":"https://i.example/a.jpg","width":10,"height":20},
              "bad":{"originalUrl":"javascript:alert(1)"},
              "ftp":{"url":"ftp://i.example/x.jpg"}
            },
            "fileMap":{
              "good":{"url":"https://downloads.fanbox.cc/f.zip","name":"f.zip"},
              "bad":{"url":"data:text/html,hi"}
            },
            "embedMap":{
              "bad_attr":{"html":"<a data-href=\\"https://evil.example/no\\">x</a>"},
              "href":{"html":"<a data-x='1' href=\\"https://example.com/p?x=1&amp;y=2\\">x</a>"},
              "src":{"html":"<img src=\\"https://example.com/i.jpg\\">"},
              "js":{"html":"<a href=\\"javascript:alert(1)\\">x</a>"}
            }}}}}
        """
        let parsed = try #require(FanboxParsers.parsePostDetail(Data(detail.utf8)))
        #expect(!parsed.isRestricted)
        #expect(!parsed.isPinned)
        #expect(parsed.images.keys.sorted() == ["good"])
        #expect(parsed.files.keys.sorted() == ["good"])
        #expect(parsed.embeds["bad_attr"]?.url == "")
        #expect(parsed.embeds["href"]?.url == "https://example.com/p?x=1&y=2")
        #expect(parsed.embeds["src"]?.url == "https://example.com/i.jpg")
        #expect(parsed.embeds["js"]?.url == "")
    }
}
