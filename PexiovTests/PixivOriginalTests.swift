import XCTest
@testable import PexiovCore

/// PixivOriginal 单测：从 1200px 图反推原图地址（对照原项目 PixivOriginalTest.kt）。
final class PixivOriginalTests: XCTestCase {

    func testCandidatesBuildOriginalUrlForEachFormat() {
        let master = "https://i.pximg.net/img-master/img/2026/02/08/09/04/02/140911578_p0_master1200.jpg"
        let urls = PixivOriginal.candidates(master, index: 0)
        XCTAssertEqual(urls, [
            "https://i.pximg.net/img-original/img/2026/02/08/09/04/02/140911578_p0.jpg",
            "https://i.pximg.net/img-original/img/2026/02/08/09/04/02/140911578_p0.png",
            "https://i.pximg.net/img-original/img/2026/02/08/09/04/02/140911578_p0.gif",
        ])
    }

    func testCandidatesUseRequestedPageIndex() {
        let master = "https://i.pximg.net/img-master/img/2026/12/13/00/01/27/153163658_p0_master1200.jpg"
        let third = PixivOriginal.candidates(master, index: 3)
        XCTAssertTrue(third.allSatisfy { $0.hasSuffix("_p3.png") || $0.hasSuffix("_p3.jpg") || $0.hasSuffix("_p3.gif") })
    }

    func testCandidatesFallBackToSourceWhenUnparsable() {
        XCTAssertEqual(PixivOriginal.candidates("https://example.com/a.jpg", index: 0), ["https://example.com/a.jpg"])
        XCTAssertTrue(PixivOriginal.candidates("").isEmpty)
        XCTAssertEqual(PixivOriginal.guessedExtension("https://x/a.PNG"), "png")
        XCTAssertEqual(PixivOriginal.guessedExtension("https://x/a"), "jpg")
    }
}
