import XCTest
import PexiovCore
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

    @MainActor
    func testAiSettingsTargetLangFollowsLanguageUntilExplicitlySet() {
        let suite = "AiSettingsTargetLangTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let langSettings = LanguageSettings(defaults: defaults)
        langSettings.setLanguage(.zhHans)

        let ai = AiSettings(defaults: defaults, languageSettings: langSettings)
        XCTAssertFalse(ai.hasExplicitTargetLang)
        XCTAssertEqual(ai.targetLang, "简体中文")

        // 未显式选择时，应用内切语言应实时更新默认目标语言，且不写入 aiTarget
        langSettings.setLanguage(.en)
        XCTAssertEqual(ai.targetLang, "English")
        XCTAssertNil(defaults.string(forKey: PrefsKeys.aiTarget))

        // 保存其他配置（传入 targetLang: nil）不应固化默认目标语言
        ai.applyTargetLang(nil)
        XCTAssertFalse(ai.hasExplicitTargetLang)
        XCTAssertNil(defaults.string(forKey: PrefsKeys.aiTarget))
        langSettings.setLanguage(.ja)
        XCTAssertEqual(ai.targetLang, "日本語")

        // 显式选择后应持久化，且不再随应用语言变化
        ai.applyTargetLang("English")
        XCTAssertTrue(ai.hasExplicitTargetLang)
        XCTAssertEqual(defaults.string(forKey: PrefsKeys.aiTarget), "English")
        langSettings.setLanguage(.zhHant)
        XCTAssertEqual(ai.targetLang, "English")

        // 清空显式覆盖后恢复跟随应用语言
        ai.applyTargetLang("")
        XCTAssertFalse(ai.hasExplicitTargetLang)
        XCTAssertNil(defaults.string(forKey: PrefsKeys.aiTarget))
        XCTAssertEqual(ai.targetLang, "繁體中文")
    }

    func testCommentsServiceStampCacheIsolatesByLanguage() async throws {
        let suite = "CommentsStampCacheTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let langSettings = LanguageSettings(defaults: defaults)
        await MainActor.run { langSettings.setLanguage(.zhHans) }

        actor FetchCounter {
            var calls = 0
            func next(lang: ResolvedLanguage) -> String {
                calls += 1
                let label = "stamps-\(lang.rawValue)-\(calls)"
                return #"{"body":{"user_status":{"stamp_series":[{"slug":"basic","name":"\#(label)","stamps":["101"]}]}}}"#
            }
        }
        let counter = FetchCounter()
        let service = CommentsService(
            languageSettings: langSettings,
            currentUid: { 42 },
            fetchStampBody: {
                await counter.next(lang: langSettings.currentResolved)
            }
        )

        // 首次加载与同语言命中缓存
        let zh1 = try await service.stampSeries()
        let zh2 = try await service.stampSeries()
        XCTAssertEqual(zh1.first?.name, "stamps-zh-Hans-1")
        XCTAssertEqual(zh2.first?.name, "stamps-zh-Hans-1")
        let callsAfterZh = await counter.calls
        XCTAssertEqual(callsAfterZh, 1)

        // 切语言后必须未命中旧语言缓存，重新拉取新语言贴纸分组名
        await MainActor.run { langSettings.setLanguage(.en) }
        let en1 = try await service.stampSeries()
        XCTAssertEqual(en1.first?.name, "stamps-en-2")
        let callsAfterEn = await counter.calls
        XCTAssertEqual(callsAfterEn, 2)

        // 切回原语言仍命中原语言分桶缓存
        await MainActor.run { langSettings.setLanguage(.zhHans) }
        let zh3 = try await service.stampSeries()
        XCTAssertEqual(zh3.first?.name, "stamps-zh-Hans-1")
        let callsAfterSwitchBack = await counter.calls
        XCTAssertEqual(callsAfterSwitchBack, 2)

        // force 刷新跳过缓存
        let zhForced = try await service.stampSeries(force: true)
        XCTAssertEqual(zhForced.first?.name, "stamps-zh-Hans-3")
        let callsAfterForce = await counter.calls
        XCTAssertEqual(callsAfterForce, 3)
    }

    func testAppAPISessionRefreshesOnInvalidGrantAndRetries() async throws {
        let invalidGrant = Data(#"{"error":{"message":"Error occurred at the OAuth process. Error Message: invalid_grant"}}"#.utf8)
        let ok = Data(#"{"error":false,"body":{}}"#.utf8)
        let base = StubAPIDataSession([(400, invalidGrant), (200, ok)])
        let refreshCounter = AsyncCounter()
        let session = AppAPISession(base: base, refresh: {
            await refreshCounter.increment()
            return .success("fresh-token")
        })
        var request = URLRequest(url: URL(string: "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android")!)
        request.setValue("Bearer stale-token", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)

        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertEqual(data, ok)
        let refreshCount = await refreshCounter.value
        XCTAssertEqual(refreshCount, 1)
        let retryRequest = await base.request(at: 1)
        XCTAssertEqual(retryRequest?.value(forHTTPHeaderField: "Authorization"), "Bearer fresh-token")
    }

    func testAppAPISessionMapsRevokedRefreshTokenToSignInExpired() async throws {
        let invalidGrant = Data(#"{"error":{"message":"invalid_grant"}}"#.utf8)
        let base = StubAPIDataSession([(400, invalidGrant)])
        let session = AppAPISession(base: base, refresh: {
            .failure(PixivError.message("登录失败 HTTP 400: {\"error\":\"invalid_grant\"}"))
        })
        var request = URLRequest(url: URL(string: "https://app-api.pixiv.net/v1/illust/recommended?filter=for_android")!)
        request.setValue("Bearer stale-token", forHTTPHeaderField: "Authorization")

        do {
            _ = try await session.data(for: request)
            XCTFail("expected sign-in expired error")
        } catch let error as PixivError {
            XCTAssertEqual(error, .message(L10n.commonSignInExpiredPleaseSign))
        }
    }

    func testAppAPISessionDoesNotRefreshNonAppAPIRequests() async throws {
        let invalidGrant = Data(#"{"error":{"message":"invalid_grant"}}"#.utf8)
        let base = StubAPIDataSession([(400, invalidGrant)])
        let refreshCounter = AsyncCounter()
        let session = AppAPISession(base: base, refresh: {
            await refreshCounter.increment()
            return .success("fresh-token")
        })
        var request = URLRequest(url: URL(string: "https://www.pixiv.net/ajax/illust/1")!)
        request.setValue("Bearer stale-token", forHTTPHeaderField: "Authorization")

        let (_, response) = try await session.data(for: request)

        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 400)
        let refreshCount = await refreshCounter.value
        XCTAssertEqual(refreshCount, 0)
        let retryRequest = await base.request(at: 1)
        XCTAssertNil(retryRequest)
    }
}

private actor AsyncCounter {
    private var count = 0

    func increment() {
        count += 1
    }

    var value: Int { count }
}

private actor StubAPIDataSession: AppAPIDataSession {
    private var responses: [(Int, Data)]
    private var recorded: [URLRequest] = []

    init(_ responses: [(Int, Data)]) {
        self.responses = responses
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        recorded.append(request)
        let next = responses.isEmpty ? (500, Data()) : responses.removeFirst()
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://app-api.pixiv.net/")!,
            statusCode: next.0,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        )!
        return (next.1, response)
    }

    func request(at index: Int) -> URLRequest? {
        recorded.indices.contains(index) ? recorded[index] : nil
    }
}
