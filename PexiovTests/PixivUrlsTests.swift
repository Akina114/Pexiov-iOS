import XCTest
@testable import PexiovCore

/// PixivUrls 的纯单测：排行 / R18 档位映射 / 搜索分页口径（对照原项目 PixivUrlsTest.kt）。
final class PixivUrlsTests: XCTestCase {

    func testRankingBuildsWebUrlWithAndWithoutDate() {
        XCTAssertEqual(
            PixivUrls.ranking(.daily, page: 1, date: nil),
            "https://www.pixiv.net/ranking.php?mode=daily&content=illust&p=1&format=json"
        )
        XCTAssertEqual(
            PixivUrls.ranking(.weekly, page: 3, date: "20261215"),
            "https://www.pixiv.net/ranking.php?mode=weekly&content=illust&p=3&date=20261215&format=json"
        )
    }

    func testR18ApiModeMapsOnlyFourLegalAppModes() {
        XCTAssertEqual(PixivUrls.r18ApiMode(.weeklyR18), "week_r18")
        XCTAssertEqual(PixivUrls.r18ApiMode(.maleR18), "day_male_r18")
        XCTAssertEqual(PixivUrls.r18ApiMode(.femaleR18), "day_female_r18")
        XCTAssertEqual(PixivUrls.r18ApiMode(.dailyR18), "day_r18")
        // 非 R18 档位兜底到 day_r18（原实现 else 分支）
        XCTAssertEqual(PixivUrls.r18ApiMode(.daily), "day_r18")
    }

    func testR18RankingConvertsOffsetAndDateFormat() {
        XCTAssertEqual(
            PixivUrls.r18Ranking(.dailyR18, page: 1, date: nil),
            "https://app-api.pixiv.net/v1/illust/ranking?mode=day_r18&filter=for_android&offset=0"
        )
        XCTAssertEqual(
            PixivUrls.r18Ranking(.weeklyR18, page: 2, date: "20261215"),
            "https://app-api.pixiv.net/v1/illust/ranking?mode=week_r18&filter=for_android&offset=30&date=2026-12-15"
        )
        // date 不是 8 位时忽略
        XCTAssertEqual(
            PixivUrls.r18Ranking(.maleR18, page: 1, date: "2026-12-15"),
            "https://app-api.pixiv.net/v1/illust/ranking?mode=day_male_r18&filter=for_android&offset=0"
        )
    }

    func testAppSearchFirstPagePopularUsesPopularPreviewForEveryone() {
        let url = PixivUrls.appSearch(query: "blue sky", page: 1, sort: 0, isPremium: false)
        XCTAssertEqual(
            url,
            "https://app-api.pixiv.net/v1/search/popular-preview/illust?word=blue+sky&search_target=keyword&filter=for_android"
        )
        XCTAssertEqual(url, PixivUrls.appSearch(query: "blue sky", page: 1, sort: 0, isPremium: true))
    }

    func testAppSearchPopularPage2NonPremiumReturnsNilToStopPaging() {
        // 非会员请求 popular_desc 会被服务端静默退回日期序 → 直接到底
        XCTAssertNil(PixivUrls.appSearch(query: "blue sky", page: 2, sort: 0, isPremium: false))
        XCTAssertNil(PixivUrls.appSearch(query: "blue sky", page: 6, sort: 0, isPremium: false))
    }

    func testAppSearchPopularPage2PremiumUsesPopularDescWithOffset() {
        let url = PixivUrls.appSearch(query: "blue sky", page: 2, sort: 0, isPremium: true)
        XCTAssertNotNil(url)
        XCTAssertTrue(url!.hasPrefix("https://app-api.pixiv.net/v1/search/illust?"))
        XCTAssertTrue(url!.contains("word=blue+sky"))
        XCTAssertTrue(url!.contains("sort=popular_desc"))
        XCTAssertTrue(url!.contains("offset=30"))
    }

    func testAppSearchDateOrderUsesDateDesc() {
        let url = PixivUrls.appSearch(query: "blue sky", page: 1, sort: 1, isPremium: false)
        XCTAssertNotNil(url)
        XCTAssertTrue(url!.contains("sort=date_desc"))
        XCTAssertTrue(url!.contains("offset=0"))
    }

    func testWebSearchEncodesQueryInPathAndWordAndKeepsPage() {
        let url = PixivUrls.webSearch(query: "a b", page: 4)
        XCTAssertEqual(
            url,
            "https://www.pixiv.net/ajax/search/artworks/a+b?word=a+b&order=date_d&mode=all&p=4&s_mode=s_tc&type=all&lang=zh"
        )
    }

    func testFixedEndpointsHaveExpectedShapes() {
        XCTAssertEqual(
            PixivUrls.recommended(),
            "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&include_ranking_illusts=false"
        )
        // 翻页游标：只认 app-api 推荐端点，外部地址回落首屏
        let cursor = "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&offset=30&max_bookmark_id_for_recommend=123"
        XCTAssertEqual(PixivUrls.recommended(cursor), cursor)
        XCTAssertEqual(
            PixivUrls.recommended("https://evil.example.com/v1/illust/recommended?x=1"),
            "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android&include_ranking_illusts=false"
        )
        XCTAssertEqual(
            PixivUrls.bookmarks(42),
            "https://app-api.pixiv.net/v1/user/bookmarks/illust?user_id=42&restrict=public&filter=for_android"
        )
        XCTAssertEqual(
            PixivUrls.related(99),
            "https://app-api.pixiv.net/v2/illust/related?illust_id=99&filter=for_android"
        )
        XCTAssertEqual(
            PixivUrls.trendingTags(),
            "https://app-api.pixiv.net/v1/trending-tags/illust?filter=for_android"
        )
        XCTAssertEqual(
            PixivUrls.searchUsers("abc"),
            "https://app-api.pixiv.net/v1/search/user?word=abc&filter=for_android"
        )
        XCTAssertEqual(PixivUrls.illustDetail(123), "https://www.pixiv.net/ajax/illust/123")
        XCTAssertEqual(PixivUrls.userInfo(7), "https://www.pixiv.net/ajax/user/7?full=1&lang=zh")
    }

    func testNovelEndpoints() {
        XCTAssertEqual(
            PixivUrls.novelSearch(query: "a b"),
            "https://www.pixiv.net/ajax/search/novels/a+b?word=a+b&order=date_d&mode=all&p=1&s_mode=s_tc"
        )
        XCTAssertEqual(PixivUrls.novelDetail(9), "https://www.pixiv.net/ajax/novel/9")
    }

    func testUserWorksEndpoints() {
        XCTAssertEqual(PixivUrls.userWorkIds(42), "https://www.pixiv.net/ajax/user/42/profile/all")
        XCTAssertEqual(
            PixivUrls.userWorks(42, ids: [101, 99]),
            "https://www.pixiv.net/ajax/user/42/profile/illusts?ids%5B%5D=101&ids%5B%5D=99&work_category=illustManga&is_first_page=1"
        )
        XCTAssertEqual(
            PixivUrls.userWorks(42, ids: []),
            "https://www.pixiv.net/ajax/user/42/profile/illusts?work_category=illustManga&is_first_page=1"
        )
    }
}
