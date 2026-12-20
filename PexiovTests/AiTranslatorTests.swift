import XCTest
@testable import PexiovCore

/// AiTranslator 核心纯逻辑单测（对照原项目 AiTranslatorTest.kt）。
final class AiTranslatorTests: XCTestCase {

    func testExtractContentReadsFirstChoice() throws {
        let body = """
            {"choices":[{"message":{"role":"assistant","content":"译文第一段\\n\\u0000\\n译文第二段"}}]}
        """
        XCTAssertEqual(try AiTranslatorCore.extractContent(body), "译文第一段\n\u{0}\n译文第二段")
    }

    func testExtractContentSurfacesApiError() {
        XCTAssertThrowsError(try AiTranslatorCore.extractContent(#"{"error":{"message":"invalid api key"}}"#)) { error in
            XCTAssertEqual((error as? PixivError)?.message, "invalid api key")
        }
    }

    func testExtractContentRejectsNonJson() {
        XCTAssertThrowsError(try AiTranslatorCore.extractContent("<html>502</html>"))
    }

    func testParseModelsReadsIds() throws {
        let body = #"{"data":[{"id":"gpt-4o-mini"},{"id":"deepseek-chat"}]}"#
        XCTAssertEqual(try AiTranslatorCore.parseModels(body), ["deepseek-chat", "gpt-4o-mini"])
    }

    func testParseModelsReturnsEmptyForUnexpectedShape() throws {
        XCTAssertEqual(try AiTranslatorCore.parseModels(#"{"object":"list"}"#), [])
        XCTAssertThrowsError(try AiTranslatorCore.parseModels("nope"))
    }

    func testBuildJsonKeepsPromptIntact() throws {
        // 段落分隔符 \u0000 和引号、反斜杠都要能原样还原，否则服务端会报「非法 JSON」
        let prompt = "第一段\u{0}第二段 \"引号\" \\ 反斜杠"
        let json = AiTranslatorCore.buildJson(prompt: prompt, model: "test-model", noThinking: true)
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertEqual(root["model"] as? String, "test-model")
        XCTAssertEqual(root["enable_thinking"] as? Bool, false)
        let messages = try XCTUnwrap(root["messages"] as? [[String: Any]])
        XCTAssertEqual(messages[0]["content"] as? String, prompt)
    }

    func testSplitTranslationSplitsOnMarkerAndCleansMarkerLeftovers() {
        let content = "第一段[[P]]第二段\\u0000第三段[[P]]  第四段  "
        XCTAssertEqual(AiTranslatorCore.splitTranslation(content), ["第一段", "第二段第三段", "第四段"])
    }

    func testSplitTranslationDropsBlankPieces() {
        XCTAssertEqual(AiTranslatorCore.splitTranslation("[[P]]只有一段[[P]]"), ["只有一段"])
    }

    func testChatUrlNormalizesEndpointForms() {
        XCTAssertEqual(AiSettingsLogic.chatUrl(endpoint: "http://host:8345/v1"), "http://host:8345/v1/chat/completions")
        XCTAssertEqual(AiSettingsLogic.chatUrl(endpoint: "https://api.deepseek.com"), "https://api.deepseek.com/v1/chat/completions")
        XCTAssertEqual(
            AiSettingsLogic.chatUrl(endpoint: "https://api.openai.com/v1/chat/completions/"),
            "https://api.openai.com/v1/chat/completions"
        )
        XCTAssertEqual(AiSettingsLogic.chatUrl(endpoint: "   "), AIConstants.defaultEndpoint)
        XCTAssertEqual(
            AiSettingsLogic.modelsUrl(endpoint: "http://host:8345/v1"),
            "http://host:8345/v1/models"
        )
    }

    func testSplitBlocksAndBatch() {
        let text = "第一段\n\n第二段  \n第三段"
        XCTAssertEqual(AiTranslatorCore.splitBlocks(text), ["第一段", "第二段", "第三段"])
        let blocks = ["aaaa", "bbbb", "cccc"]
        XCTAssertEqual(AiTranslatorCore.batch(blocks, maxCharsPerBatch: 8), [["aaaa", "bbbb"], ["cccc"]])
    }

    func testStableHashMatchesJavaStringHashCode() {
        // "简体中文".hashCode() == 962033677 == 0x3957780d (Java semantics)
        XCTAssertEqual(AiTranslatorCore.stableHashHex("简体中文"), String(962033677, radix: 16))
        XCTAssertEqual(AiTranslatorCore.stableHashHex(""), "0")
    }
}
