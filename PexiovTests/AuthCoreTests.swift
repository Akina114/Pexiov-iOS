import XCTest
@testable import PexiovCore

/// AuthCore 单测：PKCE、登录地址、请求头签名、令牌解析、错误文案。
final class AuthCoreTests: XCTestCase {

    func testBuildLoginUrlContainsChallengeAndClient() {
        let verifier = AuthCore.generateCodeVerifier()
        XCTAssertFalse(verifier.contains("+"))
        XCTAssertFalse(verifier.contains("/"))
        XCTAssertFalse(verifier.contains("="))
        let url = AuthCore.buildLoginUrl(verifier: verifier)
        XCTAssertTrue(url.hasPrefix("https://app-api.pixiv.net/web/v1/login?code_challenge="))
        XCTAssertTrue(url.hasSuffix("&code_challenge_method=S256&client=pixiv-android"))
        XCTAssertEqual(AuthCore.codeChallenge(for: verifier).count, 43)
    }

    func testCodeChallengeMatchesKnownVector() {
        // RFC 7636 示例：verifier -> S256 challenge
        XCTAssertEqual(
            AuthCore.codeChallenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"),
            "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
        )
    }

    func testClientTimeAndHashShape() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let time = AuthCore.clientTime(date)
        XCTAssertEqual(time, "2023-11-14T22:13:20+00:00")
        let hash = AuthCore.clientHash(time: time)
        XCTAssertEqual(hash.count, 32)
        XCTAssertTrue(hash.allSatisfy { $0.isHexDigit })
    }

    func testFormEncode() {
        let form = AuthCore.formEncode(["grant_type": "refresh_token", "refresh_token": "a b"])
        XCTAssertTrue(form.contains("grant_type=refresh_token"))
        XCTAssertTrue(form.contains("refresh_token=a+b"))
    }

    func testParseTokenResponse() throws {
        let body = """
            {"response":{"access_token":"at","refresh_token":"rt","expires_in":3600,
             "user":{"name":"主人","id":"12345","is_premium":true}}}
        """
        let token = try AuthCore.parseTokenResponse(Data(body.utf8))
        XCTAssertEqual(token.accessToken, "at")
        XCTAssertEqual(token.refreshToken, "rt")
        XCTAssertEqual(token.expiresIn, 3600)
        XCTAssertEqual(token.userName, "主人")
        XCTAssertEqual(token.userId, 12345)
        XCTAssertTrue(token.isPremium)
        XCTAssertThrowsError(try AuthCore.parseTokenResponse(Data(#"{"response":{}}"#.utf8)))
    }

    func testExtractCodeFromCallback() {
        let url = URL(string: "pixiv://account/login?code=abc123&via=login")!
        XCTAssertEqual(AuthCore.extractCode(from: url), "abc123")
        XCTAssertNil(AuthCore.extractCode(from: URL(string: "pixiv://account/login")!))
    }

    func testErrorTextHttpCodes() {
        XCTAssertEqual(ErrorText.of(PixivError.http(429)), I18n.t("请求太快被限流了喵（HTTP 429），歇一会儿再来"))
        XCTAssertEqual(
            ErrorText.of(PixivError.http(403)),
            I18n.format("被 pixiv 拦住啦喵（HTTP {0}），换个代理节点试试？", args: ["403"])
        )
        XCTAssertEqual(
            ErrorText.of(PixivError.message("搜索失败 HTTP 500")),
            I18n.format("pixiv 那边打喷嚏了喵（HTTP {0}），等会儿再试", args: ["500"])
        )
        XCTAssertEqual(ErrorText.of(URLError(.timedOut)), I18n.t("等太久啦喵…代理有点慢，换一个试试？"))
        XCTAssertEqual(ErrorText.of(message: "x"), ErrorText.HINT)
    }
}
