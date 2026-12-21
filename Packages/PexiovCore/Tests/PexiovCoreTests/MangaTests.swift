import Foundation
import Testing
@testable import PexiovCore

@Suite struct MangaTests {

    @Test func boxOverlapAndConflicts() {
        let a = MangaBox(left: 0, top: 0, right: 100, bottom: 100)
        let b = MangaBox(left: 50, top: 50, right: 150, bottom: 150)
        #expect(a.width == 100)
        #expect(a.area == 10_000)
        #expect(a.overlap(b) == 2500)
        #expect(!a.conflicts(b))
        let c = MangaBox(left: 10, top: 10, right: 90, bottom: 90)
        #expect(a.conflicts(c))
    }

    @Test func decodeValidatesAndNormalizes() throws {
        let raw = """
        ```json
        [
          {"box":[0.1,0.2,0.3,0.4],"text":" 你好 ","dir":"v","bold":true},
          {"box":[0,0,100,100],"text":"横排","dir":"h"},
          {"box":[1,2,3,4],"text":"too small"},
          {"box":[0,0,100,100],"text":" "},
          {"box":[0,0,100,100],"text":"重复"},
          {"text":"合并大框","box":[400,400,800,800]}
        ]
        ```
        """
        let bubbles = try MangaLettering.decode(raw: raw)
        #expect(bubbles.count == 3)
        #expect(bubbles[0].text == "你好")
        #expect(bubbles[0].box == MangaBox(left: 100, top: 200, right: 300, bottom: 400))
        #expect(bubbles[0].vertical)
        #expect(bubbles[0].bold)
        #expect(bubbles[1].text == "横排")
        #expect(bubbles[1].box == MangaBox(left: 0, top: 0, right: 100, bottom: 100))
        #expect(!bubbles[1].vertical)
        #expect(bubbles[2].box == MangaBox(left: 400, top: 400, right: 800, bottom: 800))

        #expect(try MangaLettering.decode(raw: "[]").isEmpty)
        #expect(try MangaLettering.decode(raw: #"{"text":"单个","box":[10,20,300,400]}"#).count == 1)
        #expect(try MangaLettering.decode(raw: #"{"bubbles":[{"text":"a","box":[10,20,300,400]}]}"#).count == 1)
        #expect(throws: TranslationFailure.self) { _ = try MangaLettering.decode(raw: "not json") }
        #expect(throws: TranslationFailure.self) { _ = try MangaLettering.decode(raw: "[{\"text\":\"a\"}]") }
        #expect(throws: TranslationFailure.self) {
            _ = try MangaLettering.decode(raw: #"[{"text":"a","box":[0,1,2]}]"#)
        }
    }

    @Test func decodeHintsAndEncodeRoundTrip() throws {
        let hint = MangaBox(left: 10, top: 20, right: 200, bottom: 300)
        let raw = #"[{"id":1,"text":"带编号","dir":"v"},{"id":99,"text":"无编号","box":[100,100,200,200]}]"#
        let decoded = try MangaLettering.decode(raw: raw, hints: [hint])
        #expect(decoded.count == 1)
        #expect(decoded[0].box == hint)
        let encoded = MangaLettering.encode(decoded)
        let again = try MangaLettering.decode(raw: encoded)
        #expect(again == decoded)
        let merged = MangaLettering.merge(decoded, [MangaBubble(box: MangaBox(left: 100, top: 100, right: 250, bottom: 350), text: "冲突", vertical: false)])
        #expect(merged.count == 1)
        let added = MangaLettering.merge(decoded, [MangaBubble(box: MangaBox(left: 500, top: 500, right: 700, bottom: 700), text: "新增", vertical: false)])
        #expect(added.count == 2)
    }

    @Test func alignSnapsBoxesToHints() {
        let hint = MangaBox(left: 100, top: 100, right: 300, bottom: 300)
        let bubble = MangaBubble(box: MangaBox(left: 110, top: 110, right: 290, bottom: 280), text: "译", vertical: false)
        let aligned = MangaLettering.align([bubble], hints: [hint])
        #expect(aligned[0].box == hint)
        let unrelated = MangaBubble(box: MangaBox(left: 500, top: 500, right: 600, bottom: 600), text: "译", vertical: false)
        #expect(MangaLettering.align([unrelated], hints: [hint])[0].box == unrelated.box)
    }

    @Test func promptAndVisionJson() throws {
        let prompt = MangaPrompt.build(language: "简体中文")
        #expect(prompt.contains("简体中文"))
        #expect(prompt.contains("本页没有预标框"))
        #expect(prompt.contains("只输出合法 JSON 数组"))
        let hintsPrompt = MangaPrompt.build(language: "English", hints: [MangaBox(left: 1, top: 2, right: 3, bottom: 4)])
        #expect(hintsPrompt.contains("1=[1,2,3,4]"))

        let json = MangaPrompt.buildVisionJson(
            base64: "QUJD",
            mime: "image/jpeg",
            model: "gpt-4o-mini",
            noThinking: true,
            rules: "规则",
            ollama: false,
            deepSeek: false,
            instructions: "说明"
        )
        let root = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(root["model"] as? String == "gpt-4o-mini")
        #expect(root["enable_thinking"] as? Bool == false)
        let messages = try #require(root["messages"] as? [[String: Any]])
        #expect(messages[0]["role"] as? String == "system")
        let system = try #require(messages[0]["content"] as? String)
        #expect(system.contains("说明"))
        #expect(system.contains("规则"))
        let userContent = try #require(messages[1]["content"] as? [[String: Any]])
        let image = try #require(userContent[1]["image_url"] as? [String: Any])
        #expect(image["url"] as? String == "data:image/jpeg;base64,QUJD")

        let ollamaJson = MangaPrompt.buildVisionJson(
            base64: "QUJD",
            mime: "image/png",
            model: "qwen",
            noThinking: true,
            rules: "",
            ollama: true,
            deepSeek: false,
            instructions: "说明"
        )
        let ollamaRoot = try #require(JSONSerialization.jsonObject(with: Data(ollamaJson.utf8)) as? [String: Any])
        let ollamaMessages = try #require(ollamaRoot["messages"] as? [[String: Any]])
        #expect(ollamaMessages[1]["images"] as? [String] == ["QUJD"])
        #expect(ollamaRoot["think"] as? Bool == false)
    }

    @Test func promptHintsSupplementAndNoHints() {
        let left = MangaBox(left: 110, top: 75, right: 190, bottom: 230)
        let right = MangaBox(left: 750, top: 83, right: 840, bottom: 220)
        let full = MangaPrompt.build(language: "繁體中文", hints: [left, right])
        #expect(full.contains("繁體中文"))
        #expect(full.contains("1=[110,75,190,230]"))
        #expect(full.contains("2=[750,83,840,220]"))
        #expect(full.contains("编号之外") && full.contains("\"box\""))
        #expect(full.contains("反白字") && full.contains("否定"))

        let noHints = MangaPrompt.build(language: "English")
        #expect(!noHints.contains("\"id\""))
        #expect(noHints.contains("\"box\"") && noHints.contains("English"))

        let supplement = MangaPrompt.build(language: "日本語", hints: [right], supplement: true)
        #expect(supplement.contains("仅补译") && supplement.contains("1=[750,83,840,220]"))
        #expect(!supplement.contains("\"box\"") || supplement.contains("不新增 box"))
        #expect(!supplement.contains("未编号的文字"))
        #expect(!supplement.contains("翻译整页"))
        #expect(!supplement.contains("编号之外"))
    }

}
