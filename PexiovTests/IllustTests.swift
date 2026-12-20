import XCTest
@testable import PexiovCore

/// Illust.masterUrl 的纯单测：去掉 `/c/宽x高` 裁剪段还原原图地址（对照原项目 IllustTest.kt）。
final class IllustTests: XCTestCase {

    private func illustWithUrl(_ url: String) -> Illust {
        Illust(rank: 1, id: 1, title: "t", userName: "u", userId: 0, tags: [], width: 0, height: 0, viewCount: 0, thumbUrl: url)
    }

    func testMasterUrlStripsCropSegment() {
        let thumb = "https://i.pximg.net/c/240x480/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg"
        XCTAssertEqual(
            illustWithUrl(thumb).masterUrl,
            "https://i.pximg.net/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg"
        )
    }

    func testMasterUrlKeepsUrlWithoutCropSegment() {
        let original = "https://i.pximg.net/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg"
        XCTAssertEqual(illustWithUrl(original).masterUrl, original)
    }

    func testMasterUrlKeepsShortOrUnusualUrls() {
        XCTAssertEqual(illustWithUrl("").masterUrl, "")
        XCTAssertEqual(illustWithUrl("https://i.pximg.net/a/b").masterUrl, "https://i.pximg.net/a/b")
        XCTAssertEqual(
            illustWithUrl("https://i.pximg.net/x/240x480/img/a.jpg").masterUrl,
            "https://i.pximg.net/x/240x480/img/a.jpg"
        )
        XCTAssertEqual(
            illustWithUrl("https://i.pximg.net/c/thumb/img/a.jpg").masterUrl,
            "https://i.pximg.net/c/thumb/img/a.jpg"
        )
    }

    func testPageUrlReplacesPageIndexAndKeepsSuffix() {
        let thumb = "https://i.pximg.net/c/540x540/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg"
        let illust = illustWithUrl(thumb)
        XCTAssertEqual(illust.pageUrl(0), illust.masterUrl)
        XCTAssertEqual(
            illust.pageUrl(0, thumb: true),
            "https://i.pximg.net/c/540x540_70/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg"
        )
        XCTAssertEqual(
            illust.pageUrl(3),
            "https://i.pximg.net/img-master/img/2026/12/15/00/00/00/123456_p3_master1200.jpg"
        )
        XCTAssertEqual(
            illust.pageUrl(3, thumb: true),
            "https://i.pximg.net/c/540x540_70/img-master/img/2026/12/15/00/00/00/123456_p3_master1200.jpg"
        )
    }

    func testPageUrlsCoversAllPages() {
        let thumb = "https://i.pximg.net/c/540x540/img-master/img/2026/12/15/00/00/00/123456_p0_master1200.jpg"
        var illust = illustWithUrl(thumb)
        illust.pageCount = 3
        XCTAssertEqual(illust.pageUrls.count, 3)
        XCTAssertTrue(illust.pageUrls[2].hasSuffix("_p2_master1200.jpg"))
    }

    func testPageLabelOnlyForMultiPage() {
        let thumb = "https://i.pximg.net/a_p0_b.jpg"
        XCTAssertNil(illustWithUrl(thumb).pageLabel)
        var one = illustWithUrl(thumb)
        one.pageCount = 1
        XCTAssertNil(one.pageLabel)
        var six = illustWithUrl(thumb)
        six.pageCount = 6
        XCTAssertEqual(six.pageLabel, "6P")
    }

    func testMasterUrlUpgradesSquareThumbToFullMaster() {
        let square = "https://i.pximg.net/c/250x250_80_a2/img-master/img/2026/02/08/09/04/02/140911578_p0_square1200.jpg"
        XCTAssertEqual(
            illustWithUrl(square).masterUrl,
            "https://i.pximg.net/img-master/img/2026/02/08/09/04/02/140911578_p0_master1200.jpg"
        )
    }

    func testMasterUrlRewritesCustomThumbPath() {
        let custom = "https://i.pximg.net/c/250x250_80_a2/custom-thumb/img/2026/12/13/00/01/27/153163658_p0_custom1200.jpg"
        XCTAssertEqual(
            illustWithUrl(custom).masterUrl,
            "https://i.pximg.net/img-master/img/2026/12/13/00/01/27/153163658_p0_master1200.jpg"
        )
    }
}
