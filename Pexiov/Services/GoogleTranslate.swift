import Foundation
import PexiovCore

/// 谷歌翻译免费接口（`translate_a/single`，gtx 客户端）：不用密钥。
/// 负责简介、标签词条摘要、画师留言这类短文本；漫画页与小说正文仍走 `AiTranslator`。
enum GoogleTranslate {
    private static let endpoint = "https://translate.googleapis.com/translate_a/single"
    private static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) Pexiov"
    private static let chunkSize = 1600
    private static let languageTagRegex = try! NSRegularExpression(pattern: "^[A-Za-z]{2}(-[A-Za-z]{2,4})?$")

    /// 应用里的目标语言名 → 谷歌语言码；认不出的语言名回落简体中文。
    static func languageCode(_ language: String) -> String {
        let name = language.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "简体中文": return "zh-CN"
        case "繁體中文", "繁体中文": return "zh-TW"
        case "English": return "en"
        case "日本語": return "ja"
        default:
            let range = NSRange(name.startIndex..<name.endIndex, in: name)
            return languageTagRegex.firstMatch(in: name, range: range) != nil ? name : "zh-CN"
        }
    }

    struct ChunkPiece {
        let text: String
        /// 与下一块的原始分隔：换行边界为 "\n"，超长行硬拆为 ""。
        let joinAfter: String
    }

    private struct Segment {
        let text: String
        let separatorBefore: String
    }

    /// 翻译整段文本；按行切成不超过 1600 字的块依次请求，任一块失败返回 nil。
    /// 硬拆片段用 "" 拼接、换行边界用 "\n" 拼接；纯空白片段直接透传，取消向上传播。
    static func translate(text: String, language: String) async throws -> String? {
        let source = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else { return nil }
        let target = languageCode(language)
        let pieces = chunkPieces(source)
        var output = ""
        for piece in pieces {
            try Task.checkCancellation()
            guard let transcribed = try await requestPart(piece.text, target: target) else { return nil }
            output += transcribed
            output += piece.joinAfter
        }
        let joined = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty || joined == source ? nil : joined
    }

    /// 按行分块，单块不超过 1600 字；超长单行硬切。
    static func chunk(_ text: String) -> [String] {
        chunkPieces(text).map(\.text)
    }

    static func chunkPieces(_ text: String) -> [ChunkPiece] {
        if text.count <= chunkSize {
            return [ChunkPiece(text: text, joinAfter: "")]
        }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var segments: [Segment] = []
        for (index, line) in lines.enumerated() {
            let incoming = index == 0 ? "" : "\n"
            if line.count <= chunkSize {
                segments.append(Segment(text: line, separatorBefore: incoming))
                continue
            }
            var remaining = line
            var first = true
            while !remaining.isEmpty {
                let part = String(remaining.prefix(chunkSize))
                remaining = String(remaining.dropFirst(chunkSize))
                segments.append(Segment(text: part, separatorBefore: first ? incoming : ""))
                first = false
            }
        }
        guard let first = segments.first else {
            return [ChunkPiece(text: text, joinAfter: "")]
        }
        var pieces: [ChunkPiece] = []
        var current = first.text
        for segment in segments.dropFirst() {
            if current.count + segment.separatorBefore.count + segment.text.count <= chunkSize {
                current += segment.separatorBefore + segment.text
            } else {
                pieces.append(ChunkPiece(text: current, joinAfter: segment.separatorBefore))
                current = segment.text
            }
        }
        pieces.append(ChunkPiece(text: current, joinAfter: ""))
        return pieces
    }

    private static func requestPart(_ part: String, target: String) async throws -> String? {
        if part.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return part
        }
        var components = URLComponents(string: endpoint)
        components?.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: target),
            URLQueryItem(name: "dt", value: "t"),
        ]
        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(AuthCore.formEncode(["q": part]).utf8)
        do {
            let (data, response) = try await AppHTTP.session.data(for: request)
            try Task.checkCancellation()
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                AppLog.network.error("google translate http status=\(code, privacy: .public)")
                return nil
            }
            return parse(data: data)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            AppLog.network.error("google translate request failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// 解析 gtx 响应：`[[["译文","原文",null,...], ...], ...]`，把各段译文拼起来。
    static func parse(body: String) -> String? {
        parse(data: Data(body.utf8))
    }

    static func parse(data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let segments = root.first as? [Any] else { return nil }
        var out = ""
        for element in segments {
            guard let row = element as? [Any], let piece = row.first as? String else { continue }
            out += piece
        }
        let trimmed = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
