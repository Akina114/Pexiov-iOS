import Testing
@testable import PexiovCore

@Suite struct PixivUrlsTests {

    @Test func rankingBuildsWebUrlWithAndWithoutDate() {
        #expect(PixivUrls.ranking(.daily, page: 1, date: nil) == "https://www.pixiv.net/ranking.php?mode=daily&content=illust&p=1&format=json")
        #expect(PixivUrls.ranking(.weekly, page: 3, date: "20261215") == "https://www.pixiv.net/ranking.php?mode=weekly&content=illust&p=3&date=20261215&format=json")
    }

    @Test func webPageURLsUseCanonicalPixivPaths() {
        #expect(PixivUrls.artworkPage(12345) == "https://www.pixiv.net/artworks/12345")
        #expect(PixivUrls.novelPage(6789) == "https://www.pixiv.net/novel/show.php?id=6789")
        #expect(PixivUrls.userPage(42) == "https://www.pixiv.net/users/42")
        #expect(PixivUrls.viewingSettingsPage == "https://www.pixiv.net/settings/viewing")
        #expect(PixivUrls.userSelfStatusWeb == "https://www.pixiv.net/touch/ajax/user/self/status")
        #expect(PixivUrls.userDetailAPI(42) == "https://app-api.pixiv.net/v1/user/detail?user_id=42&filter=for_android")
    }

    @Test func originalRankingUsesAllContent() {
        #expect(PixivUrls.ranking(.original, page: 1, date: nil) == "https://www.pixiv.net/ranking.php?mode=original&content=all&p=1&format=json")
        #expect(PixivUrls.ranking(.original, page: 2, date: "20261219") == "https://www.pixiv.net/ranking.php?mode=original&content=all&p=2&date=20261219&format=json")
        #expect(PixivUrls.ranking(.rookie, page: 1, date: nil) == "https://www.pixiv.net/ranking.php?mode=rookie&content=illust&p=1&format=json")
    }

    @Test func r18ApiModeMapsOnlyFourLegalAppModes() {
        #expect(PixivUrls.r18ApiMode(.weeklyR18) == "week_r18")
        #expect(PixivUrls.r18ApiMode(.maleR18) == "day_male_r18")
        #expect(PixivUrls.r18ApiMode(.femaleR18) == "day_female_r18")
        #expect(PixivUrls.r18ApiMode(.dailyR18) == "day_r18")
        #expect(PixivUrls.r18ApiMode(.daily) == "day_r18")
    }

    @Test func r18RankingConvertsOffsetAndDateFormat() {
        #expect(PixivUrls.r18Ranking(.dailyR18, page: 1, date: nil) == "https://app-api.pixiv.net/v1/illust/ranking?mode=day_r18&filter=for_android&offset=0")
        #expect(PixivUrls.r18Ranking(.weeklyR18, page: 2, date: "20261215") == "https://app-api.pixiv.net/v1/illust/ranking?mode=week_r18&filter=for_android&offset=30&date=2026-12-15")
        #expect(PixivUrls.r18Ranking(.maleR18, page: 1, date: "2026-12-15") == "https://app-api.pixiv.net/v1/illust/ranking?mode=day_male_r18&filter=for_android&offset=0")
    }

    @Test func appSearchFirstPagePopularUsesPopularPreviewForEveryone() {
        let url = PixivUrls.appSearch(query: "blue sky", page: 1, sort: 0, isPremium: false)
        #expect(url == "https://app-api.pixiv.net/v1/search/popular-preview/illust?word=blue+sky&search_target=keyword&filter=for_android")
        #expect(url == PixivUrls.appSearch(query: "blue sky", page: 1, sort: 0, isPremium: true))
        let tagUrl = PixivUrls.popularPreview("#猫 #女の子")
        #expect(tagUrl.hasSuffix("&search_target=exact_match_for_tags&filter=for_android"))
        #expect(tagUrl.contains("word=%E7%8C%AB+%E5%A5%B3%E3%81%AE%E5%AD%90"))
    }

    @Test func appSearchPopularPage2NonPremiumReturnsNilToStopPaging() {
        #expect(PixivUrls.appSearch(query: "blue sky", page: 2, sort: 0, isPremium: false) == nil)
        #expect(PixivUrls.appSearch(query: "blue sky", page: 6, sort: 0, isPremium: false) == nil)
    }

    @Test func appSearchPopularPage2PremiumUsesPopularDescWithOffset() {
        let url = PixivUrls.appSearch(query: "blue sky", page: 2, sort: 0, isPremium: true)
        #expect(url != nil)
        #expect(url!.hasPrefix("https://app-api.pixiv.net/v1/search/illust?"))
        #expect(url!.contains("word=blue+sky"))
        #expect(url!.contains("sort=popular_desc"))
        #expect(url!.contains("offset=30"))
    }

    @Test func appSearchDateOrderUsesDateDesc() {
        let url = PixivUrls.appSearch(query: "blue sky", page: 1, sort: 1, isPremium: false)
        #expect(url != nil)
        #expect(url!.contains("sort=date_desc"))
        #expect(url!.contains("offset=0"))
        #expect(url!.contains("search_target=keyword"))
    }

    @Test func appSearchTagOnlyUsesExactMatchAndTagsOnlyWord() {
        let url = PixivUrls.appSearch(query: "#猫 #女の子", page: 1, sort: 1, isPremium: false)
        #expect(url != nil)
        #expect(url!.contains("word=%E7%8C%AB+%E5%A5%B3%E3%81%AE%E5%AD%90"))
        #expect(url!.contains("search_target=exact_match_for_tags"))
        // 关键词 + 标签混写：服务端只发关键词，标签由本地过滤
        let mixed = PixivUrls.appSearch(query: "room #猫", page: 1, sort: 1, isPremium: false)
        #expect(mixed != nil)
        #expect(mixed!.contains("word=room"))
        #expect(mixed!.contains("search_target=keyword"))
    }

    @Test func appSearchEarliestOrderUsesDateAsc() {
        let url = PixivUrls.appSearch(query: "blue sky", page: 2, sort: 2, isPremium: false)
        #expect(url != nil)
        #expect(url!.contains("sort=date_asc"))
        #expect(url!.contains("offset=30"))
    }

    @Test func appSearchAppendsDateRangeOnlyWhenPresent() {
        let ranged = PixivUrls.appSearch(query: "blue sky", page: 1, sort: 1, isPremium: false, startDate: "2026-12-13", endDate: "2026-12-20")
        #expect(ranged != nil)
        #expect(ranged!.contains("&start_date=2026-12-13&end_date=2026-12-20"))
        let none = PixivUrls.appSearch(query: "blue sky", page: 1, sort: 1, isPremium: false)
        #expect(none != nil)
        #expect(!none!.contains("start_date"))
    }

    @Test func webSearchEncodesQueryInPathAndWordAndKeepsPage() {
        #expect(PixivUrls.webSearch(query: "a b", page: 4) == "https://www.pixiv.net/ajax/search/artworks/a+b?word=a+b&order=date_d&mode=all&p=4&s_mode=s_tc&type=all&lang=zh")
        let tags = PixivUrls.webSearch(query: "#猫 #女の子", page: 1, sort: 1)
        #expect(tags.contains("s_mode=s_tag_full"))
        #expect(tags.contains("word=%E7%8C%AB+%E5%A5%B3%E3%81%AE%E5%AD%90"))
    }

    @Test func webSearchSupportsSortAndDateRange() {
        let popular = PixivUrls.webSearch(query: "a b", page: 1, sort: 0)
        #expect(popular.contains("order=popular_d"))
        let earliest = PixivUrls.webSearch(query: "a b", page: 1, sort: 2, startDate: "2026-12-13", endDate: "2026-12-20")
        #expect(earliest.contains("order=date"))
        #expect(earliest.hasSuffix("&scd=2026-12-13&ecd=2026-12-20"))
        let latest = PixivUrls.webSearch(query: "a b", page: 1, sort: 1)
        #expect(latest.contains("order=date_d"))
        #expect(!latest.contains("scd="))
    }

    @Test func fixedEndpointsHaveExpectedShapes() {
        #expect(PixivUrls.recommended() == "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&include_ranking_illusts=false")
        let cursor = "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&offset=30&max_bookmark_id_for_recommend=123"
        #expect(PixivUrls.recommended(cursor) == cursor)
        #expect(PixivUrls.recommended("https://evil.example.com/v1/illust/recommended?x=1") == "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&include_ranking_illusts=false")
        #expect(PixivUrls.bookmarks(42) == "https://app-api.pixiv.net/v1/user/bookmarks/illust?user_id=42&restrict=public&filter=for_android")
        #expect(PixivUrls.related(99) == "https://app-api.pixiv.net/v2/illust/related?illust_id=99&filter=for_android")
        #expect(PixivUrls.trendingTags() == "https://app-api.pixiv.net/v1/trending-tags/illust?filter=for_android")
        #expect(PixivUrls.searchUsers("abc") == "https://app-api.pixiv.net/v1/search/user?word=abc&filter=for_android")
        #expect(PixivUrls.illustDetail(123) == "https://www.pixiv.net/ajax/illust/123")
        #expect(PixivUrls.userInfo(7) == "https://www.pixiv.net/ajax/user/7?full=1&lang=zh")
    }

    @Test func newOfficialStyleUrls() {
        #expect(PixivUrls.recommendedManga() == "https://app-api.pixiv.net/v1/manga/recommended?filter=for_android&include_ranking_label=false")
        #expect(PixivUrls.recommendedNovels() == "https://app-api.pixiv.net/v1/novel/recommended?filter=for_android&include_ranking_label=false&include_ranking_novels=false")
        #expect(PixivUrls.recommendedUsers() == "https://app-api.pixiv.net/v1/user/recommended?filter=for_android")
        #expect(PixivUrls.mypixivIllusts() == "https://app-api.pixiv.net/v2/illust/mypixiv?filter=for_android")
        #expect(PixivUrls.mypixivNovels() == "https://app-api.pixiv.net/v1/novel/mypixiv?filter=for_android")
        #expect(PixivUrls.newIllusts(contentType: "manga", maxId: 9) == "https://app-api.pixiv.net/v1/illust/new?content_type=manga&filter=for_android&max_illust_id=9")
        #expect(PixivUrls.newNovels(maxId: 8) == "https://app-api.pixiv.net/v1/novel/new?filter=for_android&max_novel_id=8")
        #expect(PixivUrls.trendingTags(kind: "novel") == "https://app-api.pixiv.net/v1/trending-tags/novel?filter=for_android")
        let cursor = "https://app-api.pixiv.net/v1/user/illusts?user_id=3&offset=30"
        #expect(PixivUrls.userIllusts(3, nextUrl: cursor) == cursor)
        #expect(PixivUrls.userIllusts(3, nextUrl: "https://evil.example.com/x") == "https://app-api.pixiv.net/v1/user/illusts?user_id=3&filter=for_android&type=illust")
        #expect(PixivUrls.userNovels(3, ids: [1, 2]) == "https://www.pixiv.net/ajax/user/3/profile/novels?ids%5B%5D=1&ids%5B%5D=2")
    }

    @Test func novelEndpoints() {
        #expect(PixivUrls.novelSearch(query: "a b") == "https://www.pixiv.net/ajax/search/novels/a+b?word=a+b&order=date_d&mode=all&p=1&s_mode=s_tc")
        #expect(PixivUrls.novelSearch(query: "#猫") == "https://www.pixiv.net/ajax/search/novels/%E7%8C%AB?word=%E7%8C%AB&order=date_d&mode=all&p=1&s_mode=s_tag_full")
        #expect(PixivUrls.novelDetail(9) == "https://www.pixiv.net/ajax/novel/9")
    }

    @Test func userWorksEndpoints() {
        #expect(PixivUrls.userWorkIds(42) == "https://www.pixiv.net/ajax/user/42/profile/all")
        #expect(PixivUrls.userWorks(42, ids: [101, 99]) == "https://www.pixiv.net/ajax/user/42/profile/illusts?ids%5B%5D=101&ids%5B%5D=99&work_category=illustManga&is_first_page=1")
        #expect(PixivUrls.userWorks(42, ids: []) == "https://www.pixiv.net/ajax/user/42/profile/illusts?work_category=illustManga&is_first_page=1")
    }

    @Test func onlyR18UrlModesAndBookmarkLinksUseExpectedQuery() {
        let webSearch = PixivUrls.webSearch(query: "cat", page: 2, sort: 1, onlyR18: true)
        #expect(webSearch.contains("mode=r18"))
        #expect(!PixivUrls.webSearch(query: "cat", page: 1).contains("mode=r18"))
        let novelWeb = PixivUrls.novelSearch(query: "cat", page: 1, sort: 0, onlyR18: true)
        #expect(novelWeb.contains("mode=r18"))
        let novelApp = PixivUrls.appNovelSearch(
            query: "cat",
            page: 2,
            sort: 1,
            isPremium: false,
            startDate: "2026-01-01",
            endDate: "2026-01-31"
        )
        #expect(novelApp != nil)
        #expect(novelApp!.contains("word=cat"))
        #expect(novelApp!.contains("offset=30"))
        #expect(novelApp!.contains("start_date=2026-01-01"))
        #expect(PixivUrls.novelBookmarks(77, restrict: "private")
            == "https://app-api.pixiv.net/v1/user/bookmarks/novel?user_id=77&restrict=private&filter=for_android")
        let safeBookmarkNext = "https://app-api.pixiv.net/v1/user/bookmarks/novel?user_id=77&restrict=private&offset=30"
        #expect(PixivUrls.novelBookmarks(77, restrict: "private", nextUrl: safeBookmarkNext) == safeBookmarkNext)
        #expect(PixivUrls.novelBookmarks(77, restrict: "private", nextUrl: "https://evil.example/x")
            .hasPrefix("https://app-api.pixiv.net/v1/user/bookmarks/novel?"))
        #expect(PixivUrls.novelBookmarkAdd == "https://app-api.pixiv.net/v2/novel/bookmark/add")
        #expect(PixivUrls.novelBookmarkDelete == "https://app-api.pixiv.net/v1/novel/bookmark/delete")
    }

    @Test func nextUrlsRequireExactHTTPSAppAPIHostAndPath() {
        #expect(PixivUrls.isSafeAppAPIURL("https://app-api.pixiv.net/v1/user/illusts?user_id=3&offset=30", path: "/v1/user/illusts"))
        #expect(!PixivUrls.isSafeAppAPIURL("https://app-api.pixiv.net/v1/user/illusts/extra?x=1", path: "/v1/user/illusts"))
        #expect(!PixivUrls.isSafeAppAPIURL("https://app-api.pixiv.net:443/v1/user/illusts?x=1", path: "/v1/user/illusts"))
        #expect(!PixivUrls.isSafeAppAPIURL("http://app-api.pixiv.net/v1/user/illusts?x=1", path: "/v1/user/illusts"))
        #expect(!PixivUrls.isSafeAppAPIURL("https://evil.example/v1/user/illusts?x=1", path: "/v1/user/illusts"))
        #expect(!PixivUrls.isSafeAppAPIURL("https://user@app-api.pixiv.net/v1/user/illusts?x=1", path: "/v1/user/illusts"))
        #expect(!PixivUrls.isSafeAppAPIURL("https://app-api.pixiv.net/v1/user/illusts?x=1#frag", path: "/v1/user/illusts"))

        let baseRecommended = "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&include_ranking_illusts=false"
        #expect(PixivUrls.recommended("https://app-api.pixiv.net/v1/illust/recommended/evil?x=1") == baseRecommended)
        #expect(PixivUrls.recommendedManga("http://app-api.pixiv.net/v1/manga/recommended?x=1")
            == "https://app-api.pixiv.net/v1/manga/recommended?filter=for_android&include_ranking_label=false")
        #expect(PixivUrls.followNovels("https://app-api.pixiv.net/v1/novel/follow/extra?x=1")
            == "https://app-api.pixiv.net/v1/novel/follow?restrict=all")
        #expect(PixivUrls.mypixivIllusts("https://app-api.pixiv.net/v2/illust/mypixiv/evil")
            == "https://app-api.pixiv.net/v2/illust/mypixiv?filter=for_android")
    }
}
