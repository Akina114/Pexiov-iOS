import Foundation

/// AI 翻译的常量与纯逻辑（与 Android 原版 `data/AiTranslator.kt` 对齐）。
public enum AIConstants {
    public static let defaultEndpoint = "https://api.openai.com/v1/chat/completions"
    public static let defaultModel = "gpt-4o-mini"
    public static var defaultTargetLang: String {
        LanguageSettings.shared.currentResolved.defaultAITargetLang
    }
    /// 纯文本分隔符：模型很乐意原样保留这种标记，比 \u0000 稳。
    public static let marker = "[[P]]"
}

public enum AiSettingsLogic {

    /// 规范化成完整的 chat/completions 地址：
    /// 用户常常只填 `http://host:port/v1` 或者 base 地址，直接拼上后缀才不会 404。
    public static func chatUrl(endpoint: String) -> String {
        var base = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        if base.isEmpty { return AIConstants.defaultEndpoint }
        if base.contains("/chat/completions") { return base }
        if base.hasSuffix("/v1") { return base + "/chat/completions" }
        return base + "/v1/chat/completions"
    }

    /// 模型列表地址（`/models`）。
    public static func modelsUrl(endpoint: String) -> String {
        let chat = chatUrl(endpoint: endpoint)
        if let range = chat.range(of: "/chat/completions") {
            return String(chat[..<range.lowerBound]) + "/models"
        }
        return chat + "/models"
    }

    public static func isReady(enabled: Bool, endpoint: String, apiKey: String, model: String) -> Bool {
        enabled
            && !endpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public enum AiTranslatorCore {

    /// 按行切块：去掉行尾空白，丢掉空行。
    public static func splitBlocks(_ text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { trimEnd(String($0)) }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// 把段落拼成批次，每批最多 `maxCharsPerBatch` 个 UTF-16 码元。
    public static func batch(_ blocks: [String], maxCharsPerBatch: Int = 900) -> [[String]] {
        var result: [[String]] = []
        var current: [String] = []
        var size = 0
        for block in blocks {
            let length = block.utf16.count
            if size + length > maxCharsPerBatch && !current.isEmpty {
                result.append(current)
                current = []
                size = 0
            }
            current.append(block)
            size += length
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// 翻译提示词（与 Android 原版逐字一致）。
    public static func buildPrompt(chunk: String, targetLang: String) -> String {
        var prompt = ""
        prompt += "你是专业小说翻译。把下面的原文翻译成\(targetLang)。\n要求：\n"
        prompt += "1. 只输出译文本身，不要解释、不要前言后语、不要代码块或引号；\n"
        prompt += "2. 原文用 \(AIConstants.marker) 分隔段落，译文也要逐段对应，段与段之间只放一个 \(AIConstants.marker)（独占一行），不要多也不要少；\n"
        prompt += "3. 每段开头不要加空格或缩进，段落内部也不要插入多余空白；\n"
        prompt += "4. 人名、地名、专有名词用常用译法，必要时保留原文；\n"
        prompt += "5. 语气贴近原文，不扩写、不删减、不合并段落。\n\n原文：\n"
        prompt += chunk
        return prompt
    }

    /// 请求体：{model, temperature, messages[]}，可选 enable_thinking=false。
    /// 用 JSONSerialization 序列化，保证 prompt 里的控制字符、引号、反斜杠都被正确转义。
    public static func buildJson(prompt: String, model: String, noThinking: Bool) -> String {
        var root: [String: Any] = [:]
        root["model"] = model
        root["temperature"] = 0.3
        if noThinking { root["enable_thinking"] = false }
        root["messages"] = [["role": "user", "content": prompt]]
        guard JSONSerialization.isValidJSONObject(root),
              let data = try? JSONSerialization.data(withJSONObject: root, options: []),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    /// 按 MARKER 切回段落；顺手清掉模型可能吐出的 \u0000 字面量。
    public static func splitTranslation(_ content: String) -> [String] {
        content.components(separatedBy: AIConstants.marker)
            .map { piece in
                piece
                    .replacingOccurrences(of: "\u{0}", with: "")
                    .replacingOccurrences(of: "\\u0000", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// 解析 `/models` 响应里的 `data[].id`（去空、字典序升序）。
    public static func parseModels(_ body: String) throws -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any] else {
            throw PixivError.message(L10n.commonResponseIsNotJson)
        }
        guard let data = root["data"] as? [Any] else { return [] }
        return data.compactMap { element -> String? in
            guard let obj = element as? [String: Any], let raw = obj["id"], !(raw is NSNull) else {
                return nil
            }
            return PixivParsers.stringValue(raw)
        }
        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        .sorted()
    }

    /// 从 chat/completions 响应里取 `choices[0].message.content`。
    public static func extractContent(_ body: String) throws -> String {
        guard let root = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any] else {
            throw PixivError.message(L10n.commonResponseIsNotJson)
        }
        if let choices = root["choices"] as? [Any],
           let first = choices.first as? [String: Any],
           let message = first["message"] as? [String: Any],
           let raw = message["content"], !(raw is NSNull) {
            let text = PixivParsers.stringValue(raw).trimmingCharacters(in: .whitespacesAndNewlines)
            return text
        }
        if let errObj = root["error"] as? [String: Any],
           let message = errObj["message"], !(message is NSNull) {
            throw PixivError.message(PixivParsers.stringValue(message))
        }
        throw PixivError.message(L10n.aiNoTranslationInResponse)
    }

    /// Java/Kotlin `String.hashCode()` 的 32 位结果（十六进制），用于译文缓存文件名（跨启动稳定）。
    public static func stableHashHex(_ string: String) -> String {
        var h: Int32 = 0
        for unit in string.utf16 {
            h = 31 &* h &+ Int32(bitPattern: UInt32(unit))
        }
        return String(UInt32(bitPattern: h), radix: 16)
    }

    private static func trimEnd(_ s: String) -> String {
        var end = s.endIndex
        while end > s.startIndex {
            let prev = s.index(before: end)
            if s[prev].isWhitespace { end = prev } else { break }
        }
        return String(s[..<end])
    }
}
