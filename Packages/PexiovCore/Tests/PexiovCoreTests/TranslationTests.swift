import Foundation
import Testing
@testable import PexiovCore

@Suite struct TranslationTests {

    @Test func engineProfileAndUrls() {
        var profile = EngineProfile(slot: .primary, endpoint: "https://api.deepseek.com", apiKey: "sk-abc", model: "deepseek-chat")
        #expect(profile.editEndpoint("https://api.deepseek.com").apiKey == "sk-abc")
        #expect(profile.editEndpoint("https://other.example").apiKey == "")
        profile.apiKey = "sk-abc"
        let deepSeek = profile.engine(noThinking: true)
        #expect(deepSeek.chatUrl == "https://api.deepseek.com/v1/chat/completions")
        #expect(deepSeek.modelsUrl == "https://api.deepseek.com/v1/models")
        #expect(deepSeek.deepSeek)
        #expect(deepSeek.ready)

        let primary = EngineProfile(slot: .primary, endpoint: "https://api.openai.com/v1/chat/completions", apiKey: "k", model: "gpt-4o-mini").engine(noThinking: false)
        #expect(primary.chatUrl == "https://api.openai.com/v1/chat/completions")
        #expect(primary.modelsUrl == "https://api.openai.com/v1/models")
        #expect(!primary.deepSeek)

        let v1 = TranslationEngine(endpoint: "http://host:8345/v1", key: "k", model: "m", noThinking: false, ollama: false)
        #expect(v1.chatUrl == "http://host:8345/v1/chat/completions")
        #expect(v1.modelsUrl == "http://host:8345/v1/models")

        let ollama = TranslationEngine(endpoint: "http://127.0.0.1:11434", key: "", model: "qwen", noThinking: true, ollama: true)
        #expect(ollama.chatUrl == "http://127.0.0.1:11434/api/chat")
        #expect(ollama.modelsUrl == "http://127.0.0.1:11434/api/tags")
        #expect(ollama.ready)
        let ollamaV1 = TranslationEngine(endpoint: "http://localhost:11434/v1/", key: "", model: "qwen", noThinking: true, ollama: true)
        #expect(ollamaV1.chatUrl == "http://localhost:11434/api/chat")
        #expect(ollamaV1.modelsUrl == "http://localhost:11434/api/tags")

        let badKey = TranslationEngine(endpoint: "http://host/v1", key: "密钥", model: "m", noThinking: false, ollama: false)
        #expect(!badKey.ready)
        #expect(badKey.requestError() == "密钥格式不正确")
        let badUrl = TranslationEngine(endpoint: "not a url", key: "k", model: "m", noThinking: false, ollama: false)
        #expect(!badUrl.ready)
        #expect(badUrl.requestError() == "请填写有效的服务地址")
    }

    @Test func responseContentClassification() throws {
        #expect(try TranslationResponse.content(#"{"choices":[{"message":{"content":" 译文 "}}]}"#, ollama: false) == "译文")
        #expect(throws: TranslationFailure.self) {
            _ = try TranslationResponse.content(#"{"choices":[{"finish_reason":"length","message":{"content":"x"}}]}"#, ollama: false)
        }
        do {
            _ = try TranslationResponse.content(#"{"choices":[{"message":{"content":"x"}}],"error":{"code":"content_policy_violation"}}"#, ollama: false)
        } catch let failure as TranslationFailure {
            #expect(failure.issue == .filtered)
        }
        do {
            _ = try TranslationResponse.content(#"{"choices":[{"message":{"content":"抱歉，我无法翻译这段内容。"}}]}"#, ollama: false)
        } catch let failure as TranslationFailure {
            #expect(failure.issue == .refused)
        }
        do {
            _ = try TranslationResponse.content(#"{"choices":[{"message":{"content":"Sorry, I cannot translate this text."}}]}"#, ollama: false)
        } catch let failure as TranslationFailure {
            #expect(failure.issue == .refused)
        }
        #expect(try TranslationResponse.content(#"{"message":{"content":"こんにちは"},"done":true}"#, ollama: true) == "こんにちは")
        do {
            _ = try TranslationResponse.content(#"{"message":{"content":"x"},"done":false}"#, ollama: true)
            Issue.record("expected truncated")
        } catch let failure as TranslationFailure {
            #expect(failure.issue == .truncated)
        }
        do {
            _ = try TranslationResponse.content(#"{"error":{"message":"invalid api key"}}"#, ollama: false)
        } catch let failure as TranslationFailure {
            #expect(failure.issue == .auth)
            #expect(failure.message == "invalid api key")
        }
        #expect(TranslationResponse.httpError(code: 400, body: "Content Exists Risk").issue == .filtered)
        #expect(TranslationResponse.httpError(code: 401, body: "").issue == .auth)
        #expect(TranslationResponse.httpError(code: 403, body: "").issue == .auth)
        #expect(TranslationResponse.httpError(code: 429, body: "").issue == .rateLimit)
        #expect(TranslationResponse.httpError(code: 504, body: "").issue == .network)
        #expect(TranslationResponse.httpError(code: 500, body: "").issue == .service)
        #expect(TranslationResponse.httpError(code: 400, body: #"{"error":{"type":"refusal"}}"#).issue == .refused)
    }

    @Test func translationRulesReadAndSuffix() throws {
        #expect(TranslationRules.normalize("\u{FEFF}a\r\nb\rc  ") == "a\nb\nc")
        #expect(TranslationRules.cacheSuffix("") == "")
        let suffix = TranslationRules.cacheSuffix("规则")
        #expect(suffix.hasPrefix("_"))
        #expect(suffix.count == 33)
        #expect(suffix == TranslationRules.cacheSuffix("规则"))
        #expect(suffix != TranslationRules.cacheSuffix("别的规则"))

        #expect(try TranslationRules.read(data: Data(" 你好 ".utf8)) == "你好")
        let override = #"{"ok":true,"content":"规则 A","defaultContent":"规则 B"}"#
        #expect(try TranslationRules.read(data: Data(override.utf8)) == "规则 A")
        let defaultOverride = #"{"defaultContent":"规则 B"}"#
        #expect(try TranslationRules.read(data: Data(defaultOverride.utf8)) == "规则 B")
        #expect(throws: TranslationRulesError.self) {
            _ = try TranslationRules.read(data: Data(#"{"ok":false,"content":"x"}"#.utf8))
        }
        #expect(throws: TranslationRulesError.self) {
            _ = try TranslationRules.read(data: Data(#"{"ok":true,"content":12}"#.utf8))
        }
        #expect(throws: TranslationRulesError.self) {
            _ = try TranslationRules.read(data: Data(#"{"ok":true}"#.utf8))
        }
        #expect(throws: TranslationRulesError.self) {
            _ = try TranslationRules.read(data: Data("   ".utf8))
        }
        #expect(throws: TranslationRulesError.self) {
            _ = try TranslationRules.read(data: Data([0xFF, 0xFE]))
        }
        #expect(throws: TranslationRulesError.self) {
            _ = try TranslationRules.read(data: Data(repeating: 0x61, count: TranslationRules.maxChars * 4 + 1))
        }
        #expect(throws: TranslationRulesError.self) {
            _ = try TranslationRules.read(data: Data("a\u{0007}b".utf8))
        }
    }

    @Test func progressAndPendingRanges() throws {
        let source = ["第一段", "第二段", "第三段", "第四段"]
        var progress = TranslationProgress(count: source.count)
        progress.lines[1] = "译二"
        let ranges = try TranslationRunner.pendingRanges(source: source, saved: progress)
        #expect(ranges == [0...0, 2...3])
        #expect(progress.done == 1)
        #expect(progress.remaining == 3)
        #expect(!progress.complete)

        var updated = progress
        updated.apply(range: 0...0, pieces: ["译一"], failure: nil)
        updated.apply(range: 2...3, pieces: nil, failure: .rateLimit)
        #expect(updated.lines[0] == "译一")
        #expect(updated.lines[2] == nil)
        #expect(updated.issues[2] == .rateLimit)
        #expect(updated.issues[3] == .rateLimit)
        #expect(updated.lines[1] == "译二")
        #expect(updated.issues[0] == nil)

        let decoded = try #require(TranslationProgress.decode(updated.encode()))
        #expect(decoded.lines == updated.lines)
        #expect(decoded.issues == updated.issues)
        #expect(TranslationProgress.decode("bad") == nil)

        #expect(try TranslationRunner.pendingRanges(source: source, saved: progress, only: 0) == [0...0])
        #expect(try TranslationRunner.pendingRanges(source: source, saved: progress, only: 1).isEmpty)
        #expect(throws: TranslationFailure.self) {
            _ = try TranslationRunner.pendingRanges(source: source, saved: progress, only: 99)
        }
        #expect(throws: TranslationFailure.self) {
            _ = try TranslationRunner.pendingRanges(source: source, saved: TranslationProgress(count: 2))
        }
        #expect(TranslationRunner.isStopIssue(.auth))
        #expect(TranslationRunner.isStopIssue(.rateLimit))
        #expect(TranslationRunner.isStopIssue(.network))
        #expect(TranslationRunner.isStopIssue(.service))
        #expect(!TranslationRunner.isStopIssue(.refused))
        #expect(!TranslationRunner.isStopIssue(.format))
    }

    @Test func promptJsonAndParsing() throws {
        #expect(TranslationPrompt.chooseMarker(blocks: ["a"], rules: "") == "[[P]]")
        #expect(TranslationPrompt.chooseMarker(blocks: ["包含[[P]]"], rules: "") == "[[[P]]]")
        #expect(TranslationPrompt.chooseMarker(blocks: ["包含[[[P]]]"], rules: "") == "[[[[P]]]]")
        let prompt = TranslationPrompt.novelPrompt(language: "简体中文", count: 3, marker: "[[P]]")
        #expect(prompt.contains("简体中文"))
        #expect(prompt.contains("本批共 3 段"))
        #expect(prompt.contains("[[P]]"))

        let openaiJson = TranslationPrompt.buildJson(
            chunk: "原文",
            model: "m",
            noThinking: true,
            rules: "规则",
            ollama: false,
            instructions: "说明",
            deepSeek: false
        )
        let openaiRoot = try #require(JSONSerialization.jsonObject(with: Data(openaiJson.utf8)) as? [String: Any])
        #expect(openaiRoot["enable_thinking"] as? Bool == false)
        let openaiMessages = try #require(openaiRoot["messages"] as? [[String: Any]])
        #expect(openaiMessages.count == 2)
        #expect(openaiMessages[0]["role"] as? String == "system")
        #expect(openaiMessages[0]["content"] as? String == "说明\n\n规则")
        #expect(openaiMessages[1]["content"] as? String == "原文")

        let deepSeekJson = TranslationPrompt.buildJson(
            chunk: "原文", model: "deepseek-chat", noThinking: true, rules: "",
            ollama: false, instructions: "说明", deepSeek: true
        )
        let deepSeekRoot = try #require(JSONSerialization.jsonObject(with: Data(deepSeekJson.utf8)) as? [String: Any])
        let thinking = try #require(deepSeekRoot["thinking"] as? [String: Any])
        #expect(thinking["type"] as? String == "disabled")
        #expect(deepSeekRoot["enable_thinking"] == nil)

        let ollamaJson = TranslationPrompt.buildJson(
            chunk: "原文", model: "qwen", noThinking: true, rules: "",
            ollama: true, instructions: "说明", deepSeek: false
        )
        let ollamaRoot = try #require(JSONSerialization.jsonObject(with: Data(ollamaJson.utf8)) as? [String: Any])
        #expect(ollamaRoot["stream"] as? Bool == false)
        #expect(ollamaRoot["think"] as? Bool == false)
        let options = try #require(ollamaRoot["options"] as? [String: Any])
        #expect((options["temperature"] as? NSNumber)?.doubleValue == 0.3)

        #expect(try TranslationPrompt.parseTranslation(content: "一[[P]]二", expected: 2, rules: "") == ["一", "二"])
        #expect(try TranslationPrompt.parseTranslation(content: "第一行\n第二行[[P]]二", expected: 2, rules: "") == ["第一行 第二行", "二"])
        #expect(throws: TranslationFailure.self) {
            _ = try TranslationPrompt.parseTranslation(content: "只有一段", expected: 2, rules: "")
        }
        #expect(throws: TranslationFailure.self) {
            _ = try TranslationPrompt.parseTranslation(content: "一[[P]]", expected: 2, rules: "")
        }
        #expect(try TranslationPrompt.parseTranslation(content: "一[[P]]", expected: 2, rules: "", allowMissing: true) == ["一", ""])
    }

    @Test func translationModelsParseBothFormats() throws {
        #expect(try TranslationModels.parse(#"{"data":[{"id":"b"},{"id":"a"},{"id":3},{"id":""}]}"#) == ["a", "b"])
        #expect(try TranslationModels.parse(#"{"models":[{"name":"qwen3:8b"},{"model":"llama3"},{"name":""}]}"#, ollama: true) == ["llama3", "qwen3:8b"])
        #expect(try TranslationModels.parse(#"{"object":"list"}"#) == [])
        #expect(throws: TranslationFailure.self) {
            _ = try TranslationModels.parse("not json")
        }
    }
}
