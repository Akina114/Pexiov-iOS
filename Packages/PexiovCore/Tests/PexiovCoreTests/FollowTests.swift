import Foundation
import Testing
@testable import PexiovCore

@Suite struct FollowTests {

    @Test func feedUrlAndParse() throws {
        #expect(FollowFeedParsers.url(offset: 0) == "https://app-api.pixiv.net/v2/illust/follow?restrict=all")
        #expect(FollowFeedParsers.url(offset: 30) == "https://app-api.pixiv.net/v2/illust/follow?restrict=all&offset=30")
        #expect(FollowFeedParsers.url(offset: -1) == nil)

        let body = """
        {"illusts":[
          {"id":101,"title":"新作","create_date":"2026-01-02T03:04:05+09:00","type":"illust",
           "image_urls":{"medium":"https://i.pximg.net/img/101.jpg","square_medium":"https://i.pximg.net/sq.jpg"},
           "user":{"id":7,"name":"","profile_image_urls":{"medium":"https://i.pximg.net/avatar.jpg"}},
           "tags":[{"name":"猫"}]},
          {"id":102,"title":"隐藏","visible":false,"user":{"id":7,"name":"A"}},
          {"id":103,"title":"静音用户","user":{"id":8,"name":"B","is_muted":true}},
          {"id":101,"title":"重复","user":{"id":7,"name":"A"}}
        ],
        "next_url":"https://app-api.pixiv.net/v2/illust/follow?restrict=all&offset=30"}
        """
        let page = try FollowFeedParsers.parse(body, offset: 0)
        #expect(page.entries.count == 1)
        let entry = page.entries[0]
        #expect(entry.work.id == 101)
        #expect(entry.work.userName == "UID 7")
        #expect(entry.work.thumbUrl == "https://i.pximg.net/img/101.jpg")
        #expect(entry.avatarUrl == "https://i.pximg.net/avatar.jpg")
        #expect(entry.work.rank == 0)
        #expect(page.nextOffset == 30)

        let appended = page.append(FeedPage(entries: page.entries, nextOffset: nil))
        #expect(appended.entries.count == 1)
        #expect(appended.nextOffset == nil)

        // 空列表时忽略 next_url
        let empty = try FollowFeedParsers.parse(#"{"illusts":[],"next_url":"https://app-api.pixiv.net/v2/illust/follow?restrict=all&offset=30"}"#)
        #expect(empty.entries.isEmpty)
        #expect(empty.nextOffset == nil)

        // 原始数据完全不合法要报错，不能静默空页
        #expect(throws: FollowFeedError.self) {
            _ = try FollowFeedParsers.parse(#"{"illusts":[{"id":1,"user":{"id":0}}]}"#)
        }
        #expect(throws: FollowFeedError.self) {
            _ = try FollowFeedParsers.parse(#"{"no_illusts":[]}"#)
        }
    }

    @Test func feedNextOffsetValidation() throws {
        let item = """
        {"id":1,"title":"t","image_urls":{"medium":"https://i.pximg.net/a.jpg"},"user":{"id":2,"name":"u"}}
        """
        func parse(_ next: String) throws -> Int? {
            let body = "{\"illusts\":[\(item)],\"next_url\":\"\(next)\"}"
            return try FollowFeedParsers.parse(body, offset: 10).nextOffset
        }
        #expect(try parse("https://app-api.pixiv.net/v2/illust/follow?restrict=all&offset=20") == 20)
        #expect(try parse("https://app-api.pixiv.net/v2/illust/follow?restrict=all&filter=for_android&offset=20") == 20)
        let bad = [
            "https://app-api.pixiv.net/v2/illust/follow?restrict=all&offset=10",
            "https://app-api.pixiv.net/v2/illust/follow?restrict=all&offset=5",
            "https://app-api.pixiv.net/v2/illust/follow?restrict=all&offset=abc",
            "https://app-api.pixiv.net/v2/illust/follow?restrict=public&offset=20",
            "https://app-api.pixiv.net/v2/illust/follow?restrict=all&filter=bad&offset=20",
            "https://app-api.pixiv.net/v2/illust/follow?restrict=all&offset=20&offset=21",
            "https://evil.example/v2/illust/follow?restrict=all&offset=20",
            "https://app-api.pixiv.net/v2/illust/follow?restrict=all&offset=20#frag",
            "https://app-api.pixiv.net/v2/illust/follow?restrict=all&offset=20&extra=1",
        ]
        for raw in bad {
            #expect(try parse(raw) == nil)
        }
    }

    @Test func followingPageParse() throws {
        #expect(FollowingParsers.url(owner: 5, visibility: .public, offset: 0)
            == "https://app-api.pixiv.net/v1/user/following?user_id=5&restrict=public&filter=for_android&offset=0")
        #expect(FollowingParsers.url(owner: 0, visibility: .public, offset: 0) == nil)

        let body = """
        {"user_previews":[
          {"user":{"id":"7","name":"画师","account":"artist","profile_image_urls":{"px_170x170":"https://i.pximg.net/a.jpg"}},
           "illusts":[
             {"id":"100","title":"作品","type":"illust","image_urls":{"square_medium":"https://i.pximg.net/w.jpg"},"user":{"id":"7","name":"画师"}},
             {"id":"101","title":"归属不对","image_urls":{"square_medium":"https://i.pximg.net/x.jpg"},"user":{"id":"8","name":"别人"}},
             {"id":"102","title":"隐藏","visible":"false","image_urls":{"square_medium":"https://i.pximg.net/y.jpg"},"user":{"id":"7","name":"画师"}},
             {"id":"100","title":"重复","image_urls":{"square_medium":"https://i.pximg.net/w.jpg"},"user":{"id":"7","name":"画师"}}
           ]},
          {"user":{"id":8,"name":"","account":"b","profile_image_urls":{}},"is_muted":"true","illusts":[{"id":"1"}]},
          {"user":{"id":0,"name":"skip"}},
          {"user":{"id":7,"name":"dup"}}
        ],
        "next_url":"https://app-api.pixiv.net/v1/user/following?filter=for_android&offset=30&restrict=public&user_id=5"}
        """
        let page = try FollowingParsers.parse(body, owner: 5, visibility: .public, offset: 0)
        #expect(page.authors.count == 2)
        let first = page.authors[0]
        #expect(first.user.userId == 7)
        #expect(first.user.name == "画师")
        #expect(first.user.avatarUrl == "https://i.pximg.net/a.jpg")
        #expect(first.account == "artist")
        #expect(first.works.map(\.id) == [100])
        #expect(first.works[0].userId == 7)
        #expect(first.works[0].userName == "画师")
        #expect(first.works[0].thumbUrl == "https://i.pximg.net/w.jpg")
        let muted = page.authors[1]
        #expect(muted.user.userId == 8)
        #expect(muted.user.name == "UID 8")
        #expect(muted.works.isEmpty)
        #expect(page.nextOffset == 30)

        let merged = page.append(FollowingPage(authors: page.authors, nextOffset: 60))
        #expect(merged.authors.count == 2)
        #expect(merged.nextOffset == 60)

        // 校验 next_url 的账号 / 可见性 / 递增 offset
        func next(_ raw: String) throws -> Int? {
            let replaced = body.replacingOccurrences(
                of: "https://app-api.pixiv.net/v1/user/following?filter=for_android&offset=30&restrict=public&user_id=5",
                with: raw
            )
            return try FollowingParsers.parse(replaced, owner: 5, visibility: .public, offset: 10).nextOffset
        }
        #expect(try next("https://app-api.pixiv.net/v1/user/following?offset=20&restrict=public&user_id=5") == 20)
        for raw in [
            "https://app-api.pixiv.net/v1/user/following?offset=5&restrict=public&user_id=5",
            "https://app-api.pixiv.net/v1/user/following?offset=20&restrict=private&user_id=5",
            "https://app-api.pixiv.net/v1/user/following?offset=20&restrict=public&user_id=6",
            "https://app-api.pixiv.net/v1/user/following?offset=20&restrict=public&user_id=5#x",
            "https://evil.example/v1/user/following?offset=20&restrict=public&user_id=5",
        ] {
            #expect(try next(raw) == nil)
        }
        // 空列表允许
        let empty = try FollowingParsers.parse(#"{"user_previews":[]}"#, owner: 5, visibility: .public, offset: 0)
        #expect(empty.authors.isEmpty)
        #expect(empty.nextOffset == nil)
        // 列表字段缺失或全部不合法应报错
        #expect(throws: FollowingError.self) {
            _ = try FollowingParsers.parse(#"{"no":1}"#, owner: 5, visibility: .public, offset: 0)
        }
        #expect(throws: FollowingError.self) {
            _ = try FollowingParsers.parse(#"{"user_previews":[{"user":{"id":0}}]}"#, owner: 5, visibility: .public, offset: 0)
        }
    }
}
