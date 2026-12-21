import Foundation
import Testing
@testable import PexiovCore

@Suite struct SeriesTests {

    @Test func refKeysAndLinks() {
        let manga = SeriesRef(id: 42, title: "t", novel: false)
        let novel = SeriesRef(id: 7, title: "n", novel: true)
        #expect(manga.key == "m42")
        #expect(novel.key == "n7")
        #expect(seriesRefFromLink("pexiov://series/n7") == SeriesRef(id: 7, title: "", novel: true))
        #expect(seriesRefFromLink("pexiov://series/m42") == SeriesRef(id: 42, title: "", novel: false))
        #expect(seriesRefFromLink("pexiov://series/x7") == nil)
        #expect(seriesRefFromLink("pexiov://series/n0") == nil)
        #expect(seriesRefFromLink("https://pixiv.net/artworks/1") == nil)
    }

    @Test func filterRespectsRatingsAiAndMutes() {
        let work = SeriesLatest(id: 10, title: "w", date: "2026-01-01T00:00:00+09:00", rating: 1, generated: false, userId: 5, tags: ["猫"])
        let ref = SeriesRef(id: 1, title: "", novel: false)
        #expect(!SeriesFilter(mature: false, explicit: false, ai: true).allows(ref: ref, work: work))
        #expect(SeriesFilter(mature: true, explicit: false, ai: true).allows(ref: ref, work: work))

        var rules = MuteRules()
        rules = rules.update(MuteEntry.tag(name: "猫")!, muted: true)
        #expect(!SeriesFilter(mature: true, explicit: false, ai: true, rules: rules).allows(ref: ref, work: work))

        let aiWork = SeriesLatest(id: 11, title: "ai", date: "", rating: 0, generated: true, userId: 6, tags: [])
        #expect(!SeriesFilter(mature: true, explicit: true, ai: false).allows(ref: ref, work: aiWork))
        #expect(SeriesFilter(mature: true, explicit: true, ai: true).allows(ref: ref, work: aiWork))
        #expect(SeriesFilter(rules: rules).hiddenUser(5) == false)
    }

    @Test func parseIllustSeries() throws {
        let body = """
        {
          "illust_series_detail": {"id": "100", "title": "连载", "series_work_count": 2,
            "x_restrict": 1, "user": {"id": 9, "name": "作者"}},
          "illust_series_latest_illust": {"id": "202", "title": "第二话", "create_date": "2026-02-02T10:00:00+09:00",
            "type": "manga", "page_count": 4, "x_restrict": 1, "ai_type": 1,
            "image_urls": {"medium": "m2"}, "series": {"id": "100", "order": 2},
            "user": {"id": 9, "name": "作者"}, "tags": [{"name": "R-18"}]},
          "illusts": [
            {"id": "202", "title": "第二话", "create_date": "2026-02-02T10:00:00+09:00",
             "type": "manga", "page_count": 4, "x_restrict": 1, "ai_type": 1,
             "image_urls": {"medium": "m2"}, "series": {"id": "100", "order": 2},
             "user": {"id": 9, "name": "作者"}, "tags": [{"name": "R-18"}]},
            {"id": "201", "title": "第一话", "create_date": "2026-01-01T10:00:00+09:00",
             "type": "manga", "page_count": 3, "x_restrict": 0, "ai_type": 1,
             "image_urls": {"square_medium": "s1"}, "series": {"id": "100", "order": 1},
             "user": {"id": 9, "name": "作者"}, "tags": [{"name": "日常"}],
             "width": 800, "height": 1200, "total_view": 33, "total_bookmarks": 12},
            {"id": "999", "title": "隐藏", "visible": false, "user": {"id": 9, "name": "作者"}},
            {"id": "998", "title": "别的系列", "series": {"id": "101"}, "user": {"id": 9, "name": "作者"}}
          ]
        }
        """
        let ref = SeriesRef(id: 100, title: "", novel: false)
        let filter = SeriesFilter(mature: true, explicit: false, ai: true)
        let page = try SeriesParsers.parse(ref: ref, body: body, filter: filter)
        #expect(page.ref == SeriesRef(id: 100, title: "连载", novel: false))
        #expect(page.total == 2)
        #expect(page.authorId == 9)
        #expect(page.nextUrl == nil)
        #expect(page.latestResolved)
        #expect(page.latest?.summary.id == 202)
        #expect(page.chapters.map(\.summary.id) == [202, 201])
        let second = try #require(page.chapters.first?.illust)
        #expect(second.type == 1)
        #expect(second.pageCount == 4)
        #expect(second.seriesId == 100)
        #expect(second.seriesTitle == "连载")
        #expect(second.seriesOrder == 2)
        #expect(second.xRestrict == 1)
        #expect(second.thumbUrl == "m2")
        let first = try #require(page.chapters.last?.illust)
        #expect(first.thumbUrl == "s1")
        #expect(first.viewCount == 33)
        #expect(first.bookmarkCount == 12)
        #expect(first.seriesOrder == 1)
    }

    @Test func parseNovelSeriesResolvesLatestAcrossPages() throws {
        let ref = SeriesRef(id: 5, title: "", novel: true)
        let firstBody = """
        {
          "novel_series_detail": {"id": 5, "title": "小说连载", "content_count": 2, "user": {"id": 3, "name": "作者"}},
          "novels": [
            {"id": 11, "title": "第一话", "create_date": "2026-01-01T00:00:00+09:00",
             "text_length": 1200, "total_bookmarks": 5, "total_view": 99,
             "image_urls": {"medium": "n1"}, "user": {"id": 3, "name": "作者"},
             "tags": ["原创"], "is_original": true, "caption": "<p>简介</p>", "series": {"id": 5, "order": 1}}
          ],
          "next_url": "https://app-api.pixiv.net/v2/novel/series?series_id=5&offset=10"
        }
        """
        let filter = SeriesFilter()
        let first = try SeriesParsers.parse(ref: ref, body: firstBody, filter: filter)
        #expect(first.latest == nil)
        #expect(!first.latestResolved)
        #expect(first.nextUrl == "https://app-api.pixiv.net/v2/novel/series?offset=10&series_id=5")
        #expect(first.chapters.count == 1)
        let novel = try #require(first.chapters.first?.novel)
        #expect(novel.id == 11)
        #expect(novel.description == "简介")
        #expect(novel.isOriginal)
        #expect(novel.seriesId == 5)
        #expect(novel.seriesTitle == "小说连载")
        #expect(novel.seriesOrder == 1)
        #expect(novel.viewCount == 99)

        let secondBody = """
        {
          "novel_series_detail": {"id": 5, "title": "小说连载", "content_count": 2, "user": {"id": 3, "name": "作者"}},
          "novels": [
            {"id": 12, "title": "第二话", "create_date": "2026-02-01T00:00:00+09:00",
             "text_length": 1500, "total_bookmarks": 6, "image_urls": {"medium": "n2"},
             "user": {"id": 3, "name": "作者"}, "tags": [], "series": {"id": 5, "order": 2}}
          ]
        }
        """
        let second = try SeriesParsers.parse(
            ref: SeriesRef(id: 5, title: "小说连载", novel: true),
            body: secondBody,
            filter: filter
        )
        #expect(second.latest?.summary.id == 12)
        #expect(second.latestResolved)
        let merged = try first.append(second)
        #expect(merged.chapters.map(\.summary.id) == [11, 12])
        #expect(merged.latest?.summary.id == 12)
        #expect(merged.nextUrl == nil)
        #expect(merged.latestResolved)
        #expect(throws: SeriesError.self) {
            _ = try first.append(first)
        }
    }

    @Test func parseExplicitHiddenLatestDoesNotFallBackToOlderChapter() throws {
        let body = """
        {
          "novel_series_detail": {"id": 8, "title": "S", "user": {"id": 1, "name": "A"}},
          "novel_series_latest_novel": {"id": 20, "title": "最新", "create_date": "2026-03-01T00:00:00+09:00",
            "x_restrict": 1, "user": {"id": 1, "name": "A"}, "series": {"id": 8}},
          "novels": [
            {"id": 20, "title": "最新", "x_restrict": 1, "user": {"id": 1, "name": "A"}, "series": {"id": 8}},
            {"id": 19, "title": "上一话", "x_restrict": 0, "user": {"id": 1, "name": "A"}, "series": {"id": 8}}
          ]
        }
        """
        let page = try SeriesParsers.parse(
            ref: SeriesRef(id: 8, title: "", novel: true),
            body: body,
            filter: SeriesFilter(mature: false)
        )
        #expect(page.latest == nil)
        #expect(page.latestResolved)
        #expect(page.hiddenLatestId == 20)
        #expect(page.chapters.map(\.summary.id) == [19])
    }

    @Test func parseRejectsMalformedOrCrossSeriesNextUrls() throws {
        func body(next: String) -> String {
            """
            {"illust_series_detail":{"id":10,"title":"S"},"illusts":[{"id":1,"title":"a","type":"illust","user":{"id":1,"name":"u"}}],
             "next_url":"\(next)"}
            """
        }
        let ref = SeriesRef(id: 10, title: "", novel: false)
        let bad = [
            "https://evil.example/v1/illust/series?illust_series_id=10&offset=5",
            "https://app-api.pixiv.net/v1/illust/series?illust_series_id=11&offset=5",
            "https://app-api.pixiv.net/v1/illust/series?illust_series_id=10&offset=0",
            "https://app-api.pixiv.net/v1/illust/series?illust_series_id=10&illust_series_id=10&offset=5",
            "https://app-api.pixiv.net/v2/novel/series?series_id=10&offset=5",
            "https://app-api.pixiv.net/v1/illust/series?illust_series_id=10",
        ]
        for raw in bad {
            #expect(throws: SeriesError.self) {
                _ = try SeriesParsers.parse(ref: ref, body: body(next: raw), filter: SeriesFilter(mature: true))
            }
        }
        let ok = try SeriesParsers.parse(
            ref: ref,
            body: body(next: "https://app-api.pixiv.net/v1/illust/series?offset=5&illust_series_id=10"),
            filter: SeriesFilter(mature: true)
        )
        #expect(ok.nextUrl == "https://app-api.pixiv.net/v1/illust/series?illust_series_id=10&offset=5")
        #expect(!ok.nextUrl!.isEmpty)
    }

    @Test func libraryRoundTripAndShelf() throws {
        let older = SeriesEntry(
            owner: 1,
            ref: SeriesRef(id: 1, title: "A", novel: false),
            followedAt: 100,
            read: [11],
            latest: SeriesLatest(id: 11, title: "L1", date: "2026-01-01T00:00:00+09:00", rating: 0, generated: false, userId: 7, tags: ["t"]),
            authorId: 7
        )
        let newerUnread = SeriesEntry(
            owner: 1,
            ref: SeriesRef(id: 2, title: "", novel: true),
            followedAt: 90,
            latest: SeriesLatest(id: 22, title: "L2", date: "2026-02-01T00:00:00+09:00", rating: 1, generated: true, userId: 8, tags: []),
            authorId: 8
        )
        let otherOwner = SeriesEntry(owner: 2, ref: SeriesRef(id: 3, title: "C", novel: false), followedAt: 50)
        let encoded = SeriesLibrary.encode([older, newerUnread, otherOwner])
        let decoded = try SeriesLibrary.decode(encoded)
        #expect(decoded.count == 3)
        #expect(decoded[older.key] == older)
        #expect(decoded[newerUnread.key] == newerUnread)
        #expect(decoded[otherOwner.key] == otherOwner)

        let shelf = SeriesLibrary.shelf(items: Array(decoded.values), owner: 1, filter: SeriesFilter(mature: true))
        #expect(shelf.map(\.ref.id) == [2, 1])
        #expect(shelf[0].unread)
        #expect(!shelf[1].unread)

        // R-18 关闭时最新篇被藏起来，但系列本身仍在架上
        let filtered = SeriesLibrary.shelf(items: Array(decoded.values), owner: 1, filter: SeriesFilter(mature: false))
        #expect(filtered.first(where: { $0.ref.id == 2 })?.latest == nil)

        #expect(throws: SeriesError.self) {
            _ = try SeriesLibrary.decode("not json")
        }
        #expect(throws: SeriesError.self) {
            _ = try SeriesLibrary.decode(#"[{"owner":1,"id":2,"novel":"maybe","since":1,"read":[]}]"#)
        }
        #expect(throws: SeriesError.self) {
            _ = try SeriesLibrary.decode(#"[{"owner":1,"id":2,"novel":true,"since":-1,"read":[]}]"#)
        }
    }

    @Test func entryMarkUnfollowAndRefresh() {
        let ref = SeriesRef(id: 4, title: "Old", novel: false)
        var entry = SeriesEntry(owner: 1, ref: ref)
        #expect(!entry.followed)
        #expect(!entry.unread)
        let page = SeriesPage(
            ref: SeriesRef(id: 4, title: "New", novel: false),
            total: 3,
            chapters: [],
            latest: SeriesChapter(summary: SeriesLatest(id: 40, title: "L", date: "", rating: 0, generated: false, userId: 5)),
            nextUrl: nil,
            authorId: 5
        )
        let refreshed = entry.refresh(page)!
        #expect(refreshed.ref.title == "New")
        #expect(refreshed.latest?.id == 40)
        #expect(refreshed.authorId == 5)
        #expect(refreshed.unread)
        let marked = refreshed.mark(40)
        #expect(!marked.unread)
        #expect(marked.mark(40) == marked)
        let unfollowed = marked.unfollow()
        #expect(!unfollowed.followed)
        #expect(unfollowed.latest == nil)
        #expect(unfollowed.read == [40])
        #expect(entry.refresh(SeriesPage(ref: SeriesRef(id: 99, title: "X", novel: false), total: 0, chapters: [], latest: nil, nextUrl: nil)) == nil)
        entry = refreshed
    }
}
