import XCTest
@testable import PexiovCore

/// SearchRules 的纯单测：门槛过滤、去重、翻页预算与到底判定（对照原项目 SearchRulesTest.kt）。
final class SearchRulesTests: XCTestCase {

    private func illust(id: Int64, bookmarks: Int = 0, views: Int = 0) -> Illust {
        Illust(
            rank: 0, id: id, title: "t\(id)", userName: "u", userId: 0, tags: [],
            width: 0, height: 0, viewCount: views, thumbUrl: "", bookmarkCount: bookmarks
        )
    }

    func testMatchesRequiresBothThresholdsInclusive() {
        let item = illust(id: 1, bookmarks: 500, views: 1000)
        XCTAssertTrue(SearchRules.matches(item, minBookmarks: 500, minViews: 1000))
        XCTAssertFalse(SearchRules.matches(item, minBookmarks: 501, minViews: 1000))
        XCTAssertFalse(SearchRules.matches(item, minBookmarks: 500, minViews: 1001))
        // 0 = 不限
        XCTAssertTrue(SearchRules.matches(item, minBookmarks: 0, minViews: 0))
        XCTAssertTrue(SearchRules.matches(illust(id: 2, bookmarks: 0, views: 0), minBookmarks: 0, minViews: 0))
    }

    func testPageBudgetIsOneWithoutThresholdAndClampedTo1To10WithThreshold() {
        XCTAssertEqual(SearchRules.pageBudget(minBookmarks: 0, minViews: 0, requested: 6), 1)
        XCTAssertEqual(SearchRules.pageBudget(minBookmarks: 0, minViews: 0, requested: 50), 1)
        XCTAssertEqual(SearchRules.pageBudget(minBookmarks: 500, minViews: 0, requested: 6), 6)
        XCTAssertEqual(SearchRules.pageBudget(minBookmarks: 0, minViews: 1000, requested: 6), 6)
        XCTAssertEqual(SearchRules.pageBudget(minBookmarks: 500, minViews: 0, requested: 0), 1)
        XCTAssertEqual(SearchRules.pageBudget(minBookmarks: 500, minViews: 0, requested: 50), 10)
    }

    func testAppendFilteredFiltersByThresholdKeepsOrderAndDedupesAcrossPages() {
        var out: [Illust] = []
        var seen = Set<Int64>()
        let page1 = [
            illust(id: 1, bookmarks: 600, views: 2000),
            illust(id: 2, bookmarks: 100, views: 2000),
            illust(id: 3, bookmarks: 500, views: 1000),
        ]
        XCTAssertEqual(SearchRules.appendFiltered(&out, seen: &seen, batch: page1, minBookmarks: 500, minViews: 1000), 2)
        XCTAssertEqual(out.map(\.id), [1, 3])

        // 第二页里 3 是重复的，4 达标，5 浏览量不够
        let page2 = [
            illust(id: 3, bookmarks: 999, views: 9999),
            illust(id: 4, bookmarks: 800, views: 5000),
            illust(id: 5, bookmarks: 800, views: 999),
        ]
        XCTAssertEqual(SearchRules.appendFiltered(&out, seen: &seen, batch: page2, minBookmarks: 500, minViews: 1000), 1)
        XCTAssertEqual(out.map(\.id), [1, 3, 4])
    }

    func testAppendFilteredWithoutThresholdKeepsOrderAndDedupes() {
        var out: [Illust] = []
        var seen = Set<Int64>()
        XCTAssertEqual(
            SearchRules.appendFiltered(&out, seen: &seen, batch: [illust(id: 1), illust(id: 2), illust(id: 1)], minBookmarks: 0, minViews: 0),
            2
        )
        XCTAssertEqual(out.map(\.id), [1, 2])
        XCTAssertEqual(SearchRules.appendFiltered(&out, seen: &seen, batch: [illust(id: 2)], minBookmarks: 0, minViews: 0), 0)
    }

    func testIsLastPageTrueOnlyWhenBatchSmallerThan20() {
        XCTAssertEqual(SearchRules.MIN_PAGE_SIZE, 20)
        XCTAssertTrue(SearchRules.isLastPage(0))
        XCTAssertTrue(SearchRules.isLastPage(19))
        XCTAssertFalse(SearchRules.isLastPage(20))
        XCTAssertFalse(SearchRules.isLastPage(30))
        XCTAssertFalse(SearchRules.isLastPage(36))
    }
}
