import Foundation
import Testing
@testable import PexiovCore

@Suite struct AiTranslatorTests {

    @Test func extractContentReadsFirstChoice() throws {
        let body = """
            {"choices":[{"message":{"role":"assistant","content":"译文第一段\\n\\u0000\\n译文第二段"}}]}
        """
        #expect(try AiTranslatorCore.extractContent(body) == "译文第一段\n\u{0}\n译文第二段")
    }

    @Test func extractContentSurfacesApiError() {
        #expect {
            try AiTranslatorCore.extractContent(#"{"error":{"message":"invalid api key"}}"#)
        } throws: { error in
            (error as? PixivError)?.message == "invalid api key"
        }
    }

    @Test func extractContentRejectsNonJson() {
        #expect(throws: (any Error).self) {
            try AiTranslatorCore.extractContent("<html>502</html>")
        }
    }

    @Test func parseModelsReadsIds() throws {
        let body = #"{"data":[{"id":"gpt-4o-mini"},{"id":"deepseek-chat"}]}"#
        #expect(try AiTranslatorCore.parseModels(body) == ["deepseek-chat", "gpt-4o-mini"])
    }

    @Test func parseModelsReturnsEmptyForUnexpectedShape() throws {
        #expect(try AiTranslatorCore.parseModels(#"{"object":"list"}"#) == [])
        #expect(throws: (any Error).self) { try AiTranslatorCore.parseModels("nope") }
    }

    @Test func buildJsonKeepsPromptIntact() throws {
        let prompt = "第一段\u{0}第二段 \"引号\" \\ 反斜杠"
        let json = AiTranslatorCore.buildJson(prompt: prompt, model: "test-model", noThinking: true)
        let root = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(root["model"] as? String == "test-model")
        #expect(root["enable_thinking"] as? Bool == false)
        let messages = try #require(root["messages"] as? [[String: Any]])
        #expect(messages[0]["content"] as? String == prompt)
    }

    @Test func splitTranslationSplitsOnMarkerAndCleansMarkerLeftovers() {
        let content = "第一段[[P]]第二段\\u0000第三段[[P]]  第四段  "
        #expect(AiTranslatorCore.splitTranslation(content) == ["第一段", "第二段第三段", "第四段"])
    }

    @Test func splitTranslationDropsBlankPieces() {
        #expect(AiTranslatorCore.splitTranslation("[[P]]只有一段[[P]]") == ["只有一段"])
    }

    @Test func chatUrlNormalizesEndpointForms() {
        #expect(AiSettingsLogic.chatUrl(endpoint: "http://host:8345/v1") == "http://host:8345/v1/chat/completions")
        #expect(AiSettingsLogic.chatUrl(endpoint: "https://api.deepseek.com") == "https://api.deepseek.com/v1/chat/completions")
        #expect(AiSettingsLogic.chatUrl(endpoint: "https://api.openai.com/v1/chat/completions/") == "https://api.openai.com/v1/chat/completions")
        #expect(AiSettingsLogic.chatUrl(endpoint: "   ") == AIConstants.defaultEndpoint)
        #expect(AiSettingsLogic.modelsUrl(endpoint: "http://host:8345/v1") == "http://host:8345/v1/models")
    }

    @Test func splitBlocksAndBatch() {
        let text = "第一段\n\n第二段  \n第三段"
        #expect(AiTranslatorCore.splitBlocks(text) == ["第一段", "第二段", "第三段"])
        let blocks = ["aaaa", "bbbb", "cccc"]
        #expect(AiTranslatorCore.batch(blocks, maxCharsPerBatch: 8) == [["aaaa", "bbbb"], ["cccc"]])
    }

    @Test func stableHashMatchesJavaStringHashCode() {
        #expect(AiTranslatorCore.stableHashHex("简体中文") == String(962033677, radix: 16))
        #expect(AiTranslatorCore.stableHashHex("") == "0")
    }
}

@Suite struct AuthCoreTests {

    @Test func buildLoginUrlContainsChallengeAndClient() {
        let verifier = AuthCore.generateCodeVerifier()
        #expect(!verifier.contains("+"))
        #expect(!verifier.contains("/"))
        #expect(!verifier.contains("="))
        let url = AuthCore.buildLoginUrl(verifier: verifier)
        #expect(url.hasPrefix("https://app-api.pixiv.net/web/v1/login?code_challenge="))
        #expect(url.hasSuffix("&code_challenge_method=S256&client=pixiv-android"))
        #expect(AuthCore.codeChallenge(for: verifier).count == 43)
    }

    @Test func codeChallengeMatchesKnownVector() {
        #expect(AuthCore.codeChallenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func clientTimeAndHashShape() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let time = AuthCore.clientTime(date)
        #expect(time == "2023-11-14T22:13:20+00:00")
        let hash = AuthCore.clientHash(time: time)
        #expect(hash.count == 32)
        #expect(hash.allSatisfy { $0.isHexDigit })
    }

    @Test func formEncode() {
        let form = AuthCore.formEncode(["grant_type": "refresh_token", "refresh_token": "a b"])
        #expect(form.contains("grant_type=refresh_token"))
        #expect(form.contains("refresh_token=a+b"))
    }

    @Test func parseTokenResponse() throws {
        let body = """
            {"response":{"access_token":"at","refresh_token":"rt","expires_in":3600,
             "user":{"name":"主人","id":"12345","is_premium":true}}}
        """
        let token = try AuthCore.parseTokenResponse(Data(body.utf8))
        #expect(token.accessToken == "at")
        #expect(token.refreshToken == "rt")
        #expect(token.expiresIn == 3600)
        #expect(token.userName == "主人")
        #expect(token.userId == 12345)
        #expect(token.isPremium)
        #expect(throws: (any Error).self) {
            try AuthCore.parseTokenResponse(Data(#"{"response":{}}"#.utf8))
        }
    }

    @Test func extractCodeFromCallback() {
        let url = URL(string: "pixiv://account/login?code=abc123&via=login")!
        #expect(AuthCore.extractCode(from: url) == "abc123")
        #expect(AuthCore.extractCode(from: URL(string: "pixiv://account/login")!) == nil)
    }

    @Test func errorTextHttpCodes() {
        #expect(ErrorText.of(PixivError.http(429)) == L10n.errorTooManyRequestsHttp429)
        #expect(
            ErrorText.of(PixivError.http(403))
                == L10n.errorPixivBlockedTheRequestHttp("403")
        )
        #expect(
            ErrorText.of(PixivError.message("搜索失败 HTTP 500"))
                == L10n.errorPixivSneezedHttpTryAgain("500")
        )
        #expect(ErrorText.of(PixivError.message(L10n.commonSignInExpiredPleaseSign)) == L10n.commonSignInExpiredPleaseSign)
        #expect(ErrorText.of(URLError(.timedOut)) == L10n.errorConnectionTimedOutTryAnother)
        #expect(ErrorText.of(message: "x") == ErrorText.HINT)
    }
}
