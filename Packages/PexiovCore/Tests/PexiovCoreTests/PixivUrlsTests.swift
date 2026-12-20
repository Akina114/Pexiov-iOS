import Testing
@testable import PexiovCore

@Suite struct PixivUrlsTests {

    @Test func rankingBuildsWebUrlWithAndWithoutDate() {
        #expect(PixivUrls.ranking(.daily, page: 1, date: nil) == "https://www.pixiv.net/ranking.php?mode=daily&content=illust&p=1&format=json")
        #expect(PixivUrls.ranking(.weekly, page: 3, date: "20261215") == "https://www.pixiv.net/ranking.php?mode=weekly&content=illust&p=3&date=20261215&format=json")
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
        let url = PixivUrls.appSearch(query: "blue sky", page: 1, popular: true, isPremium: false)
        #expect(url == "https://app-api.pixiv.net/v1/search/popular-preview/illust?word=blue+sky&search_target=partial_match_for_tags&filter=for_android")
        #expect(url == PixivUrls.appSearch(query: "blue sky", page: 1, popular: true, isPremium: true))
    }

    @Test func appSearchPopularPage2NonPremiumReturnsNilToStopPaging() {
        #expect(PixivUrls.appSearch(query: "blue sky", page: 2, popular: true, isPremium: false) == nil)
        #expect(PixivUrls.appSearch(query: "blue sky", page: 6, popular: true, isPremium: false) == nil)
    }

    @Test func appSearchPopularPage2PremiumUsesPopularDescWithOffset() {
        let url = PixivUrls.appSearch(query: "blue sky", page: 2, popular: true, isPremium: true)
        #expect(url != nil)
        #expect(url!.hasPrefix("https://app-api.pixiv.net/v1/search/illust?"))
        #expect(url!.contains("word=blue+sky"))
        #expect(url!.contains("sort=popular_desc"))
        #expect(url!.contains("offset=30"))
    }

    @Test func appSearchDateOrderUsesDateDesc() {
        let url = PixivUrls.appSearch(query: "blue sky", page: 1, popular: false, isPremium: false)
        #expect(url != nil)
        #expect(url!.contains("sort=date_desc"))
        #expect(url!.contains("offset=0"))
    }

    @Test func webSearchEncodesQueryInPathAndWordAndKeepsPage() {
        #expect(PixivUrls.webSearch(query: "a b", page: 4) == "https://www.pixiv.net/ajax/search/artworks/a+b?word=a+b&order=date_d&mode=all&p=4&s_mode=s_tag_full&type=all&lang=zh")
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

    @Test func novelEndpoints() {
        #expect(PixivUrls.novelSearch(query: "a b") == "https://www.pixiv.net/ajax/search/novels/a+b?word=a+b&order=date_d&mode=all&p=1&s_mode=s_tag")
        #expect(PixivUrls.novelDetail(9) == "https://www.pixiv.net/ajax/novel/9")
    }
}
