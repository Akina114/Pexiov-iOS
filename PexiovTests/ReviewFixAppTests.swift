import XCTest
@testable import Pexiov

final class ReviewFixAppTests: XCTestCase {

    func testWebBrowserPolicyTightened() {
        XCTAssertTrue(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://www.pixiv.net/artworks/1")!))
        XCTAssertTrue(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://www.fanbox.cc/@creator")!))
        XCTAssertTrue(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://www.fanbox.cc/tags/plans")!))
        XCTAssertTrue(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://www.pixiv.net/tags/login")!))
        XCTAssertFalse(WebBrowserPolicy.shouldOpenInApp(URL(string: "http://www.pixiv.net/artworks/1")!))
        XCTAssertFalse(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://evilpixiv.net/")!))
        XCTAssertFalse(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://example.com/")!))
        XCTAssertFalse(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://www.pixiv.net/login")!))
        XCTAssertFalse(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://login.pixiv.net/")!))
        XCTAssertFalse(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://www.fanbox.cc/@abc/plans")!))
        XCTAssertFalse(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://downloads.fanbox.cc/a.jpg")!))
        XCTAssertFalse(WebBrowserPolicy.shouldOpenInApp(URL(string: "https://checkout.fanbox.cc/pay")!))
    }

    func testGoogleTranslateChunkBoundariesAndParsing() {
        XCTAssertEqual(GoogleTranslate.languageCode("日本語"), "ja")
        XCTAssertEqual(GoogleTranslate.languageCode("English"), "en")
        XCTAssertEqual(GoogleTranslate.languageCode("繁體中文"), "zh-TW")
        XCTAssertEqual(GoogleTranslate.languageCode("不存在的语言"), "zh-CN")
        XCTAssertEqual(GoogleTranslate.languageCode("en-US"), "en-US")

        let hard = String(repeating: "a", count: 1610)
        let hardPieces = GoogleTranslate.chunkPieces(hard)
        XCTAssertEqual(hardPieces.count, 2)
        XCTAssertEqual(hardPieces[0].text.count, 1600)
        XCTAssertEqual(hardPieces[0].joinAfter, "")
        XCTAssertEqual(hardPieces[1].text.count, 10)

        let newline = String(repeating: "a", count: 1600) + "\n" + String(repeating: "b", count: 10)
        let newlinePieces = GoogleTranslate.chunkPieces(newline)
        XCTAssertEqual(newlinePieces.count, 2)
        XCTAssertEqual(newlinePieces[0].joinAfter, "\n")
        XCTAssertEqual(newlinePieces[1].text, String(repeating: "b", count: 10))

        let blankLine = "a\n" + String(repeating: " ", count: 1600)
        let blankPieces = GoogleTranslate.chunkPieces(blankLine)
        XCTAssertEqual(blankPieces.count, 2)
        XCTAssertEqual(blankPieces[0].joinAfter, "\n")
        XCTAssertTrue(blankPieces[1].text.allSatisfy { $0 == " " })

        let parsed = GoogleTranslate.parse(body: #"[[["你好","hello",null,null,10]],null,"en"]"#)
        XCTAssertEqual(parsed, "你好")
        let multi = GoogleTranslate.parse(body: #"[[["Hello","こんにちは",null],[" world","世界",null]],null,"ja"]"#)
        XCTAssertEqual(multi, "Hello world")
        XCTAssertNil(GoogleTranslate.parse(body: "not json"))
        XCTAssertNil(GoogleTranslate.parse(body: #"[[["   "]]]"#))
    }

    func testPixivWebSessionDomainUidAndCSRF() {
        XCTAssertTrue(PixivWebSession.isPixivDomain("pixiv.net"))
        XCTAssertTrue(PixivWebSession.isPixivDomain(".pixiv.net"))
        XCTAssertTrue(PixivWebSession.isPixivDomain("www.pixiv.net"))
        XCTAssertTrue(PixivWebSession.isPixivDomain("A.PIXIV.NET"))
        XCTAssertFalse(PixivWebSession.isPixivDomain("evilpixiv.net"))
        XCTAssertFalse(PixivWebSession.isPixivDomain("pixiv.net.evil"))
        XCTAssertFalse(PixivWebSession.isPixivDomain(""))

        let stringUid = #"{"body":{"user_status":{"user_id":" 12345 "}}}"#
        XCTAssertEqual(PixivWebSession.parseWebUid(stringUid), 12345)
        let numberUid = #"{"body":{"user_status":{"user_id":678}}}"#
        XCTAssertEqual(PixivWebSession.parseWebUid(numberUid), 678)
        let boolUid = #"{"body":{"user_status":{"user_id":true}}}"#
        XCTAssertEqual(PixivWebSession.parseWebUid(boolUid), 0)
        XCTAssertEqual(PixivWebSession.parseWebUid("not json"), 0)
        XCTAssertEqual(PixivWebSession.parseWebUid(#"{"body":null}"#), 0)

        let escapedHTML = #"\"api\":{\"token\":\"0123456789abcdef\"}"#
        XCTAssertEqual(PixivWebSession.parseCSRFToken(escapedHTML), "0123456789abcdef")
        let plainHTML = #""api":{"token":"abcdef0123456789"}"#
        XCTAssertEqual(PixivWebSession.parseCSRFToken(plainHTML), "abcdef0123456789")
        XCTAssertNil(PixivWebSession.parseCSRFToken(#""api":{"token":"short"}"#))
        XCTAssertNil(PixivWebSession.parseCSRFToken(""))
    }

    func testWebFailureMappingClassification() {
        let rate = WebFailureMapping.generic(
            code: 429,
            message: "",
            rateLimit: "RATE",
            badRequestFallback: "BAD"
        )
        XCTAssertEqual(rate.0, "RATE")
        XCTAssertFalse(rate.1)

        let login = WebFailureMapping.generic(
            code: 401,
            message: "Please login again",
            rateLimit: "RATE",
            badRequestFallback: "BAD"
        )
        XCTAssertTrue(login.1)
        XCTAssertNotEqual(login.0, "BAD")

        let badRequest = WebFailureMapping.generic(
            code: 403,
            message: "",
            rateLimit: "RATE",
            badRequestFallback: "BAD"
        )
        XCTAssertEqual(badRequest.0, "BAD")
        XCTAssertFalse(badRequest.1)

        let server = WebFailureMapping.generic(
            code: 500,
            message: "",
            rateLimit: "RATE",
            badRequestFallback: "BAD"
        )
        XCTAssertFalse(server.1)
        XCTAssertTrue(server.0.contains("500"))

        let unprocessable = PixivWebSession.webFailureMessage(code: 422, message: "")
        XCTAssertFalse(unprocessable.1)
        XCTAssertNotEqual(unprocessable.0, "BAD")
    }
}
