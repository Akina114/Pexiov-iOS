import Foundation
import PexiovCore

/// 调 AI 翻译小说正文：按段落分批，并发 3 路，保留段落结构（对应原版 `AiTranslator`）。
@MainActor
final class AiTranslator {
    static let shared = AiTranslator()

    private let concurrency = 3

    /// 把 text 翻成 targetLang，返回逐段译文。
    func translateNovel(
        _ text: String,
        onProgress: @escaping (Int, Int) -> Void = { _, _ in }
    ) async -> Result<[String], Error> {
        let settings = AiSettings.shared
        guard settings.isReady else {
            return .failure(PixivError.message("AI 翻译还没配置"))
        }
        let blocks = AiTranslatorCore.splitBlocks(text)
        guard !blocks.isEmpty else {
            return .failure(PixivError.message("没有可翻译的正文"))
        }
        let batches = AiTranslatorCore.batch(blocks)
        let targetLang = settings.targetLang
        let model = settings.model
        let noThinking = settings.noThinking

        var done = 0
        do {
            var collected: [Int: [String]] = [:]
            try await withThrowingTaskGroup(of: (Int, [String]).self) { group in
                var nextIndex = 0

                func addNextIfNeeded() -> Bool {
                    guard nextIndex < batches.count else { return false }
                    let idx = nextIndex
                    let chunk = batches[idx]
                    nextIndex += 1
                    group.addTask { [self] in
                        let pieces = try await self.translateBatch(
                            chunk,
                            targetLang: targetLang,
                            model: model,
                            noThinking: noThinking
                        )
                        return (idx, pieces)
                    }
                    return true
                }

                for _ in 0..<concurrency {
                    if !addNextIfNeeded() { break }
                }
                while let (idx, pieces) = try await group.next() {
                    collected[idx] = pieces
                    done += 1
                    onProgress(done, batches.count)
                    _ = addNextIfNeeded()
                }
            }
            let ordered = (0..<batches.count).flatMap { collected[$0] ?? [] }
            return .success(ordered)
        } catch {
            return .failure(error)
        }
    }

    private func translateBatch(
        _ blocks: [String],
        targetLang: String,
        model: String,
        noThinking: Bool
    ) async throws -> [String] {
        let chunk = blocks.joined(separator: "\n\(AIConstants.marker)\n")
        let prompt = AiTranslatorCore.buildPrompt(chunk: chunk, targetLang: targetLang)
        var payload = AiTranslatorCore.buildJson(prompt: prompt, model: model, noThinking: noThinking)
        let apiKey = AiSettings.shared.apiKey
        let chatUrlString = AiSettings.shared.chatUrl()

        var attempt = 0
        var lastError: String?
        while attempt < 2 {
            let response: (Int, String)
            do {
                response = try await post(urlString: chatUrlString, body: payload, apiKey: apiKey)
            } catch {
                // 连接被中途掐断时重试一次
                lastError = error.localizedDescription
                attempt += 1
                if attempt >= 2 {
                    throw PixivError.message("翻译中断：\(error.localizedDescription)")
                }
                continue
            }
            let code = response.0
            let body = response.1
            if (200...299).contains(code) {
                let content = try AiTranslatorCore.extractContent(body)
                return AiTranslatorCore.splitTranslation(content)
            }
            // 有的服务端不认 enable_thinking：去掉该字段再试一次
            if code == 400 && body.contains("enable_thinking") && payload.contains("enable_thinking") {
                payload = AiTranslatorCore.buildJson(prompt: prompt, model: model, noThinking: false)
                attempt += 1
                lastError = String(body.prefix(160))
                continue
            }
            throw PixivError.message("翻译失败 HTTP \(code)：\(String(body.prefix(160)))")
        }
        throw PixivError.message(lastError ?? "翻译失败")
    }

    private func post(urlString: String, body: String, apiKey: String) async throws -> (Int, String) {
        guard let url = URL(string: urlString) else {
            throw PixivError.message("接口地址无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(body.utf8)
        let (data, response) = try await AppHTTP.aiSession.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (code, String(data: data, encoding: .utf8) ?? "")
    }

    /// 拉取可用模型（OpenAI 兼容的 `/models`）。
    func fetchModels() async -> Result<[String], Error> {
        let settings = AiSettings.shared
        guard !settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(PixivError.message("先填 API Key"))
        }
        guard let url = URL(string: settings.modelsUrl()) else {
            return .failure(PixivError.message("接口地址无效"))
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(settings.apiKey)", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await AppHTTP.aiModelsSession.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = String(data: data, encoding: .utf8) ?? ""
            guard (200..<300).contains(code) else {
                throw PixivError.message("HTTP \(code)：\(String(body.prefix(120)))")
            }
            let models = try AiTranslatorCore.parseModels(body)
            return .success(models)
        } catch {
            return .failure(error)
        }
    }
}

/// 译文缓存：每篇小说 + 目标语言存一个纯文本文件，一行一段（对应 `data/AiTranslationCache.kt`）。
enum AiTranslationCache {
    private static func directory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("ai-translations", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func file(novelId: Int64, lang: String) -> URL {
        let safeLang = AiTranslatorCore.stableHashHex(lang)
        return directory().appendingPathComponent("\(novelId)_\(safeLang).txt")
    }

    static func load(novelId: Int64, lang: String) -> [String]? {
        let url = file(novelId: novelId, lang: lang)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let lines = text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return lines.isEmpty ? nil : lines
    }

    @discardableResult
    static func save(novelId: Int64, lang: String, paragraphs: [String]) -> Bool {
        let url = file(novelId: novelId, lang: lang)
        do {
            try paragraphs.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            return true
        } catch {
            return false
        }
    }

    static func has(novelId: Int64, lang: String) -> Bool {
        FileManager.default.fileExists(atPath: file(novelId: novelId, lang: lang).path)
    }

    static func clearAll() {
        let dir = directory()
        if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for f in files { try? FileManager.default.removeItem(at: f) }
        }
    }
}
