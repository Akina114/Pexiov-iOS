import Testing
@testable import PexiovCore

@Suite struct SearchRulesTests {

    private func illust(id: Int64, bookmarks: Int = 0, views: Int = 0) -> Illust {
        Illust(rank: 0, id: id, title: "t\(id)", userName: "u", userId: 0, tags: [], width: 0, height: 0, viewCount: views, thumbUrl: "", bookmarkCount: bookmarks)
    }

    @Test func matchesRequiresBothThresholdsInclusive() {
        let item = illust(id: 1, bookmarks: 500, views: 1000)
        #expect(SearchRules.matches(item, minBookmarks: 500, minViews: 1000))
        #expect(!SearchRules.matches(item, minBookmarks: 501, minViews: 1000))
        #expect(!SearchRules.matches(item, minBookmarks: 500, minViews: 1001))
        #expect(SearchRules.matches(item, minBookmarks: 0, minViews: 0))
        #expect(SearchRules.matches(illust(id: 2, bookmarks: 0, views: 0), minBookmarks: 0, minViews: 0))
    }

    @Test func pageBudgetIsOneWithoutThresholdAndClampedTo1To10WithThreshold() {
        #expect(SearchRules.pageBudget(minBookmarks: 0, minViews: 0, requested: 6) == 1)
        #expect(SearchRules.pageBudget(minBookmarks: 0, minViews: 0, requested: 50) == 1)
        #expect(SearchRules.pageBudget(minBookmarks: 500, minViews: 0, requested: 6) == 6)
        #expect(SearchRules.pageBudget(minBookmarks: 0, minViews: 1000, requested: 6) == 6)
        #expect(SearchRules.pageBudget(minBookmarks: 500, minViews: 0, requested: 0) == 1)
        #expect(SearchRules.pageBudget(minBookmarks: 500, minViews: 0, requested: 50) == 10)
    }

    @Test func appendFilteredFiltersByThresholdKeepsOrderAndDedupesAcrossPages() {
        var out: [Illust] = []
        var seen = Set<Int64>()
        let page1 = [
            illust(id: 1, bookmarks: 600, views: 2000),
            illust(id: 2, bookmarks: 100, views: 2000),
            illust(id: 3, bookmarks: 500, views: 1000),
        ]
        #expect(SearchRules.appendFiltered(&out, seen: &seen, batch: page1, minBookmarks: 500, minViews: 1000) == 2)
        #expect(out.map(\.id) == [1, 3])
        let page2 = [
            illust(id: 3, bookmarks: 999, views: 9999),
            illust(id: 4, bookmarks: 800, views: 5000),
            illust(id: 5, bookmarks: 800, views: 999),
        ]
        #expect(SearchRules.appendFiltered(&out, seen: &seen, batch: page2, minBookmarks: 500, minViews: 1000) == 1)
        #expect(out.map(\.id) == [1, 3, 4])
    }

    @Test func appendFilteredWithoutThresholdKeepsOrderAndDedupes() {
        var out: [Illust] = []
        var seen = Set<Int64>()
        #expect(SearchRules.appendFiltered(&out, seen: &seen, batch: [illust(id: 1), illust(id: 2), illust(id: 1)], minBookmarks: 0, minViews: 0) == 2)
        #expect(out.map(\.id) == [1, 2])
        #expect(SearchRules.appendFiltered(&out, seen: &seen, batch: [illust(id: 2)], minBookmarks: 0, minViews: 0) == 0)
    }

    @Test func isLastPageTrueOnlyWhenBatchSmallerThan20() {
        #expect(SearchRules.MIN_PAGE_SIZE == 20)
        #expect(SearchRules.isLastPage(0))
        #expect(SearchRules.isLastPage(19))
        #expect(!SearchRules.isLastPage(20))
        #expect(!SearchRules.isLastPage(30))
        #expect(!SearchRules.isLastPage(36))
    }

    @Test func requiredTagsMatchAllIgnoringCase() {
        let item = Illust(rank: 0, id: 1, title: "t", userName: "u", userId: 0, tags: ["猫", "女の子", "Original"], width: 0, height: 0, viewCount: 0, thumbUrl: "")
        #expect(SearchRules.matches(item, minBookmarks: 0, minViews: 0, requiredTags: ["猫"]))
        #expect(SearchRules.matches(item, minBookmarks: 0, minViews: 0, requiredTags: ["猫", "女の子"]))
        #expect(SearchRules.matches(item, minBookmarks: 0, minViews: 0, requiredTags: ["original"]))
        #expect(!SearchRules.matches(item, minBookmarks: 0, minViews: 0, requiredTags: ["猫", "空"]))
        #expect(SearchRules.pageBudget(minBookmarks: 0, minViews: 0, requested: 6, hasTagFilter: true) == 6)
        #expect(SearchRules.pageBudget(minBookmarks: 0, minViews: 0, requested: 0, hasTagFilter: true) == 1)
        var out: [Illust] = []
        var seen = Set<Int64>()
        #expect(SearchRules.appendFiltered(&out, seen: &seen, batch: [item], minBookmarks: 0, minViews: 0, requiredTags: ["猫"]) == 1)
    }

    @Test func thresholdLevelsMatchUpstream() {
        #expect(SearchRules.bookmarkLevels == [0, 250, 500, 1000, 5000, 10000, 50000, 100000])
        #expect(SearchRules.viewLevels == [0, 1000, 5000, 10000])
        #expect(SearchRules.levelLabel(0) == "不限")
        #expect(SearchRules.levelLabel(250) == "250+")
        #expect(SearchRules.levelLabel(1000) == "1000+")
        #expect(SearchRules.levelLabel(10000) == "1万+")
        #expect(SearchRules.levelLabel(50000) == "5万+")
        #expect(SearchRules.levelLabel(100000) == "10万+")
    }
}
