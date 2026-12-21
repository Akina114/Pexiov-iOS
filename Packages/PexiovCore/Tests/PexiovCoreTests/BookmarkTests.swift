import Foundation
import Testing
@testable import PexiovCore

@Suite struct BookmarkTests {

    @Test func bookmarkTagsSplitsWhitespaceAndPreservesOrder() {
        let tags = bookmarkTags(" cat  猫\u{3000}dog cat ")
        #expect(tags == ["cat", "猫", "dog"])
        #expect(bookmarkTags("   ").isEmpty)
    }

    @Test func selectionValidation() {
        #expect(BookmarkSelection(visibility: .private, tags: ["猫", "cat"]).valid)
        #expect(!BookmarkSelection(visibility: .private, tags: ["bad tag"]).valid)
        #expect(!BookmarkSelection(visibility: .private, tags: ["bad\ntag"]).valid)
        #expect(!BookmarkSelection(visibility: .private, tags: ["bad\u{0007}tag"]).valid)
        #expect(!BookmarkSelection(visibility: .public, tags: [""]).valid)
    }

    @Test func queryUrlBuildsExpectedParameters() throws {
        let publicQuery = BookmarkQuery(owner: 123, visibility: .public, tag: "猫")
        let url = try publicQuery.url(cursor: BookmarkCursor(offset: 24))
        let comps = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(comps.host == "app-api.pixiv.net")
        #expect(comps.path == "/v1/user/bookmarks/illust")
        let items = comps.queryItems ?? []
        #expect(items.contains(URLQueryItem(name: "user_id", value: "123")))
        #expect(items.contains(URLQueryItem(name: "restrict", value: "public")))
        #expect(items.contains(URLQueryItem(name: "filter", value: "for_android")))
        #expect(items.contains(URLQueryItem(name: "tag", value: "猫")))
        #expect(items.contains(URLQueryItem(name: "offset", value: "24")))

        let tagsQuery = BookmarkQuery(owner: 123, visibility: .private, listTags: true)
        let tagsUrl = try tagsQuery.url(cursor: BookmarkCursor(maxId: 99))
        let tagComps = try #require(URLComponents(url: tagsUrl, resolvingAgainstBaseURL: false))
        #expect(tagComps.path == "/v1/user/bookmark-tags/illust")
        let tagItems = tagComps.queryItems ?? []
        #expect(!tagItems.contains(where: { $0.name == "filter" }))
        #expect(tagItems.contains(URLQueryItem(name: "max_bookmark_id", value: "99")))
        #expect(throws: BookmarkError.invalidQuery) {
            _ = try BookmarkQuery(owner: 0, visibility: .public).url()
        }
    }

    @Test func nextCursorValidatesAndAdvances() throws {
        let query = BookmarkQuery(owner: 123, visibility: .public, tag: "猫")
        let firstRoot: [String: Any] = [
            "next_url": "https://app-api.pixiv.net/v1/user/bookmarks/illust?filter=for_android&max_bookmark_id=100&restrict=public&tag=%E7%8C%AB&user_id=123",
        ]
        let first = try #require(try query.next(root: firstRoot, current: nil))
        #expect(first.maxId == 100)
        #expect(first.offset == nil)

        let secondRoot: [String: Any] = [
            "next_url": "https://app-api.pixiv.net/v1/user/bookmarks/illust?max_bookmark_id=99&restrict=public&tag=%E7%8C%AB&user_id=123",
        ]
        let second = try #require(try query.next(root: secondRoot, current: first))
        #expect(second.maxId == 99)

        // offset 只能递增
        let offsetRoot: [String: Any] = [
            "next_url": "https://app-api.pixiv.net/v1/user/bookmarks/illust?offset=30&restrict=public&tag=%E7%8C%AB&user_id=123",
        ]
        let offset = try #require(try query.next(root: offsetRoot, current: BookmarkCursor(offset: 10)))
        #expect(offset.offset == 30)
        #expect(throws: BookmarkError.invalidCursor) {
            _ = try query.next(root: ["next_url": "https://app-api.pixiv.net/v1/user/bookmarks/illust?offset=10&restrict=public&tag=%E7%8C%AB&user_id=123"], current: BookmarkCursor(offset: 10))
        }

        // 账号 / 可见性 / 标签 / 路径 / 重复参数 / 非法数字都要拒绝
        let badUrls = [
            "https://app-api.pixiv.net/v1/user/bookmarks/illust?max_bookmark_id=50&restrict=public&tag=%E7%8C%AB&user_id=999",
            "https://app-api.pixiv.net/v1/user/bookmarks/illust?max_bookmark_id=50&restrict=private&tag=%E7%8C%AB&user_id=123",
            "https://app-api.pixiv.net/v1/user/bookmarks/illust?max_bookmark_id=50&restrict=public&tag=dog&user_id=123",
            "https://app-api.pixiv.net/v1/user/bookmark-tags/illust?max_bookmark_id=50&restrict=public&user_id=123",
            "https://evil.example/v1/user/bookmarks/illust?max_bookmark_id=50&restrict=public&tag=%E7%8C%AB&user_id=123",
            "https://app-api.pixiv.net/v1/user/bookmarks/illust?max_bookmark_id=50&max_bookmark_id=40&restrict=public&tag=%E7%8C%AB&user_id=123",
            "https://app-api.pixiv.net/v1/user/bookmarks/illust?max_bookmark_id=abc&restrict=public&tag=%E7%8C%AB&user_id=123",
            "https://app-api.pixiv.net/v1/user/bookmarks/illust?restrict=public&tag=%E7%8C%AB&user_id=123",
        ]
        for raw in badUrls {
            #expect(throws: BookmarkError.invalidCursor) {
                _ = try query.next(root: ["next_url": raw], current: nil)
            }
        }
        #expect(throws: BookmarkError.invalidCursor) {
            _ = try query.next(root: ["next_url": "https://app-api.pixiv.net/v1/user/bookmarks/illust?offset=50&restrict=public&tag=%E7%8C%AB&user_id=123"], current: first)
        }
        #expect(try query.next(root: [:], current: nil) == nil)
        #expect(throws: BookmarkError.invalidCursor) {
            _ = try query.next(root: ["next_url": 12], current: nil)
        }
    }

    @Test func parseDetailHandlesSavedAndUnsaved() throws {
        let savedBody = """
        {"bookmark_detail":{"is_bookmarked":true,"restrict":"public","tags":[
          {"name":"猫","is_registered":true},
          {"name":"dog","is_registered":false},
          {"name":"猫","is_registered":true}
        ]}}
        """
        let saved = try BookmarkParsers.parseDetail(savedBody)
        #expect(saved.saved == BookmarkSelection(visibility: .public, tags: ["猫"]))
        #expect(saved.suggestions == ["猫", "dog"])

        let unsavedBody = """
        {"bookmark_detail":{"is_bookmarked":false,"restrict":"private","tags":[
          {"name":"cat","is_registered":false}
        ]}}
        """
        let unsaved = try BookmarkParsers.parseDetail(unsavedBody)
        #expect(unsaved.saved == nil)
        #expect(unsaved.suggestions == ["cat"])

        // 未收藏却带已注册标签、缺少字段、非法可见性都视为损坏
        let badBodies = [
            #"{"bookmark_detail":{"is_bookmarked":false,"tags":[{"name":"cat","is_registered":true}]}}"#,
            #"{"bookmark_detail":{"is_bookmarked":true,"restrict":"friends","tags":[]}}"#,
            #"{"bookmark_detail":{"is_bookmarked":"true","restrict":"public","tags":[]}}"#,
            #"{"bookmark_detail":{"is_bookmarked":true,"restrict":"public","tags":[{"name":"cat"}]}}"#,
            #"{"bookmark_detail":{"is_bookmarked":true,"restrict":"public","tags":[{"name":" ","is_registered":true}]}}"#,
            #"{"error":true}"#,
        ]
        for body in badBodies {
            #expect(throws: BookmarkError.self) {
                _ = try BookmarkParsers.parseDetail(body)
            }
        }
    }

    @Test func parseWorksFiltersHiddenAndKeepsDuplicatesOut() throws {
        let body = """
        {"illusts":[
          {"id":1,"title":"first","type":"manga","page_count":"3","x_restrict":1,"illust_ai_type":2,
           "image_urls":{"square_medium":"sq1"},"user":{"id":10,"name":"A"},"tags":[{"name":"t1"}],
           "width":100,"height":200,"total_view":55,"total_bookmarks":9},
          {"id":2,"title":"hidden","visible":false,"user":{"id":10,"name":"A"}},
          {"id":3,"title":"muted user","user":{"id":11,"name":"B","is_muted":true}},
          {"id":1,"title":"dup","user":{"id":10,"name":"A"}},
          {"id":4,"title":"second","type":"ugoira","illustType":0,"pageCount":2,
           "image_urls":{"medium":"m4"},"user":{"id":12,"name":"C"},"x_restrict":0,"ai_type":0}
        ]}
        """
        let works = try BookmarkParsers.parseWorks(body)
        #expect(works.map(\.id) == [1, 4])
        #expect(works[0].type == 1)
        #expect(works[0].pageCount == 3)
        #expect(works[0].xRestrict == 1)
        #expect(works[0].aiType == 2)
        #expect(works[0].thumbUrl == "sq1")
        #expect(works[0].bookmarkCount == 9)
        #expect(works[0].viewCount == 55)
        #expect(works[0].rank == 1)
        #expect(works[1].type == 2)
        #expect(works[1].pageCount == 2)
        #expect(works[1].thumbUrl == "m4")
        #expect(works[1].rank == 5)

        #expect(throws: BookmarkError.self) {
            _ = try BookmarkParsers.parseWorks(#"{"illusts":[{"title":"no id"}]}"#)
        }
        #expect(throws: BookmarkError.self) {
            _ = try BookmarkParsers.parseWorks(#"{"illusts":"bad"}"#)
        }
        #expect(throws: BookmarkError.invalidResponse("收藏请求失败")) {
            _ = try BookmarkParsers.parseWorks(#"{"error":true}"#)
        }
    }

    @Test func parseTagsAndPageCursors() throws {
        let body = """
        {"bookmark_tags":[{"name":"猫","count":4},{"name":"dog","count":"2"},{"name":"猫","count":4}],
         "next_url":"https://app-api.pixiv.net/v1/user/bookmark-tags/illust?max_bookmark_id=20&restrict=public&user_id=123"}
        """
        let query = BookmarkQuery(owner: 123, visibility: .public, listTags: true)
        let page = try BookmarkParsers.parseTagsPage(body, query: query, current: nil)
        #expect(page.items == [BookmarkTag(name: "猫", count: 4), BookmarkTag(name: "dog", count: 2)])
        #expect(page.next?.maxId == 20)

        let worksBody = """
        {"illusts":[{"id":7,"title":"w","user":{"id":1,"name":"u"}}],
         "next_url":"https://app-api.pixiv.net/v1/user/bookmarks/illust?offset=30&restrict=public&user_id=123"}
        """
        let worksQuery = BookmarkQuery(owner: 123, visibility: .public)
        let worksPage = try BookmarkParsers.parseWorksPage(worksBody, query: worksQuery, current: nil)
        #expect(worksPage.items.map(\.id) == [7])
        #expect(worksPage.next?.offset == 30)

        #expect(throws: BookmarkError.self) {
            _ = try BookmarkParsers.parseTags(#"{"bookmark_tags":[{"name":"x","count":-1}]}"#)
        }
        #expect(throws: BookmarkError.self) {
            _ = try BookmarkParsers.parseTags(#"{"bookmark_tags":[{"name":" ","count":1}]}"#)
        }
    }

    @Test func formEncodesTargetAndRejectsInvalid() throws {
        let target = BookmarkSelection(visibility: .private, tags: ["猫", "cat"])
        let form = try BookmarkParsers.form(id: 99, target: target)
        #expect(form["illust_id"] == "99")
        #expect(form["restrict"] == "private")
        #expect(form["tags[]"] == "cat 猫")

        let delete = try BookmarkParsers.form(id: 99, target: nil)
        #expect(delete == ["illust_id": "99"])
        #expect(throws: BookmarkError.invalidQuery) {
            _ = try BookmarkParsers.form(id: 0, target: nil)
        }
        #expect(throws: BookmarkError.invalidQuery) {
            _ = try BookmarkParsers.form(id: 9, target: BookmarkSelection(visibility: .public, tags: ["bad tag"]))
        }
    }
}
