import Foundation
import PexiovCore

struct MangaPageResult: Sendable {
    let bubbles: [MangaBubble]
    let imageData: Data
}

/// 漫画页翻译（对应原版 `AiTranslator.translateMangaPage` / `translateVisionJson`）：
/// 把整页压缩图发给视觉模型，解析带坐标的译文气泡并缓存。
@MainActor
final class MangaTranslator {
    static let shared = MangaTranslator()

    func translatePage(
        url: String,
        illustId: Int64,
        pageIndex: Int,
        force: Bool = false
    ) async -> Result<MangaPageResult, TranslationFailure> {
        let settings = AiSettings.shared
        let engine = settings.snapshot()
        let rules = settings.activeRules
        let language = settings.targetLang
        guard settings.isReady else {
            return .failure(TranslationFailure(.service, message: I18n.t("请先配置当前翻译引擎")))
        }
        if let error = engine.requestError() {
            return .failure(TranslationFailure(.service, message: error))
        }
        let imageData: Data
        do {
            imageData = try await ImageLoader.shared.rawData(for: url)
        } catch {
            return .failure(TranslationFailure(.network, message: I18n.t("读取漫画页失败")))
        }
        guard !imageData.isEmpty, imageData.count <= 12 * 1024 * 1024 else {
            return .failure(TranslationFailure(.format, message: I18n.t("漫画页过大或为空")))
        }
        if !force,
           let cached = MangaTranslationCache.load(illustId: illustId, page: pageIndex, lang: language, rules: rules),
           let bubbles = try? MangaLettering.decode(raw: cached) {
            return .success(MangaPageResult(bubbles: bubbles, imageData: imageData))
        }
        guard let chatURL = URL(string: engine.chatUrl) else {
            return .failure(TranslationFailure(.service, message: I18n.t("请填写有效的服务地址")))
        }
        let base64 = imageData.base64EncodedString()
        let mime = Self.mimeType(imageData)
        let instructions = MangaPrompt.build(language: language)
        var disableThinking = engine.noThinking
        while true {
            let payload = MangaPrompt.buildVisionJson(
                base64: base64,
                mime: mime,
                model: engine.model,
                noThinking: disableThinking,
                rules: rules,
                ollama: engine.ollama,
                deepSeek: engine.deepSeek,
                instructions: instructions
            )
            var request = URLRequest(url: chatURL)
            request.httpMethod = "POST"
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            if !engine.key.isEmpty {
                request.setValue("Bearer \(engine.key)", forHTTPHeaderField: "Authorization")
            }
            request.httpBody = Data(payload.utf8)
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await AppHTTP.aiSession.data(for: request)
            } catch let error as URLError where error.code == .cancelled {
                return .failure(TranslationFailure(.network, message: I18n.t("已取消")))
            } catch is CancellationError {
                return .failure(TranslationFailure(.network, message: I18n.t("已取消")))
            } catch {
                return .failure(TranslationFailure(.network))
            }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = String(data: data, encoding: .utf8) ?? ""
            if (200..<300).contains(code) {
                do {
                    let content = try TranslationResponse.content(body, ollama: engine.ollama)
                    let bubbles = try MangaLettering.decode(raw: content)
                    MangaTranslationCache.save(
                        illustId: illustId,
                        page: pageIndex,
                        lang: language,
                        rules: rules,
                        raw: MangaLettering.encode(bubbles)
                    )
                    return .success(MangaPageResult(bubbles: bubbles, imageData: imageData))
                } catch let failure as TranslationFailure {
                    return .failure(failure)
                } catch {
                    return .failure(TranslationFailure(.format))
                }
            }
            let failure = TranslationResponse.httpError(code: code, body: body)
            let field = engine.ollama ? "think" : (engine.deepSeek ? "thinking" : "enable_thinking")
            if code == 400, disableThinking, failure.issue == .service, body.contains(field) {
                disableThinking = false
                continue
            }
            return .failure(failure)
        }
    }

    private static func mimeType(_ data: Data) -> String {
        if data.count >= 2, data[0] == 0x89, data[1] == 0x50 { return "image/png" }
        if data.count >= 2, data[0] == 0xFF, data[1] == 0xD8 { return "image/jpeg" }
        if data.count >= 3, data[0] == 0x47, data[1] == 0x49, data[2] == 0x46 { return "image/gif" }
        return "image/jpeg"
    }
}

enum MangaTranslationCache {
    private static func directory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("manga-translations", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func file(illustId: Int64, page: Int, lang: String, rules: String) -> URL {
        let langHash = AiTranslatorCore.stableHashHex(lang)
        let suffix = TranslationRules.cacheSuffix(rules)
        return directory().appendingPathComponent("\(illustId)_p\(page)_\(langHash)\(suffix).json")
    }

    static func load(illustId: Int64, page: Int, lang: String, rules: String) -> String? {
        let url = file(illustId: illustId, page: page, lang: lang, rules: rules)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    static func save(illustId: Int64, page: Int, lang: String, rules: String, raw: String) {
        let url = file(illustId: illustId, page: page, lang: lang, rules: rules)
        try? raw.write(to: url, atomically: true, encoding: .utf8)
    }

    static func clearAll() {
        let dir = directory()
        if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in files { try? FileManager.default.removeItem(at: file) }
        }
    }

    static func stats() -> (count: Int, bytes: Int64) {
        let dir = directory()
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else { return (0, 0) }
        var count = 0
        var bytes: Int64 = 0
        for file in files where file.pathExtension == "json" {
            count += 1
            bytes += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return (count, bytes)
    }
}
