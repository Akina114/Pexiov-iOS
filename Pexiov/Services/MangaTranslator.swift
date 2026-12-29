import CryptoKit
import Foundation
import PexiovCore

/// 漫画逐页翻译执行器（对应原版 `AiTranslator.kt` 的漫画部分）：
/// 视觉模型识图译文，配合本机 MangaInk 字迹提示、连通气泡拆分、补译与并发逐页翻译。
enum MangaTranslator {
    static let maxWorkers = 3

    /// 翻译取 1200px 版本控制请求体积；已是 master 地址就原样用。
    static func visionUrl(_ url: String) -> String {
        guard url.contains("/img-original/") else { return url }
        let replaced = url.replacingOccurrences(of: "/img-original/", with: "/img-master/")
        guard let regex = try? NSRegularExpression(pattern: "_p(\\d+)\\.(png|jpe?g|gif)$") else {
            return replaced
        }
        let ns = replaced as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: replaced, range: range) else { return replaced }
        let page = ns.substring(with: match.range(at: 1))
        return ns.replacingCharacters(in: match.range, with: "_p\(page)_master1200.jpg")
    }

    /// 拉漫画页图片（带 Referer），返回字节与 MIME。
    static func fetchPage(_ url: String) async throws -> (data: Data, mime: String) {
        let target = visionUrl(url)
        let data: Data
        do {
            data = try await ImageLoader.shared.rawData(for: target)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw TranslationFailure(.network)
        }
        guard !data.isEmpty, data.count <= 16 * 1024 * 1024 else {
            throw TranslationFailure(.format)
        }
        return (data, mimeType(data))
    }

    static func mimeType(_ data: Data) -> String {
        if data.count >= 2, data[0] == 0x89, data[1] == 0x50 { return "image/png" }
        if data.count >= 2, data[0] == 0xFF, data[1] == 0xD8 { return "image/jpeg" }
        if data.count >= 3, data[0] == 0x47, data[1] == 0x49, data[2] == 0x46 { return "image/gif" }
        return "image/jpeg"
    }

    /// 解码页面并交给 MangaInk 提取本机字迹框。
    static func bubbleHints(data: Data) throws -> [MangaBox] {
        guard let bitmap = MangaImageCodec.decode(data: data),
              let ink = MangaInk(pixels: bitmap.pixels, width: bitmap.width, height: bitmap.height) else {
            throw TranslationFailure(.format)
        }
        return ink.hints()
    }

    /// 单页视觉翻译请求：返回已对齐并编码的气泡 JSON 字符串。
    static func translatePage(
        base64: String,
        mime: String,
        hints: [MangaBox],
        engine: TranslationEngine,
        language: String,
        rules: String,
        supplement: Bool = false
    ) async throws -> String {
        guard engine.ready else {
            throw TranslationFailure(.service, message: L10n.aiSetUpTheCurrentTranslation)
        }
        guard let chatURL = URL(string: engine.chatUrl) else {
            throw TranslationFailure(.service, message: L10n.commonEnterAValidServiceUrl)
        }
        let instructions = MangaPrompt.build(language: language, hints: hints, supplement: supplement)
        var disableThinking = engine.noThinking
        while true {
            try Task.checkCancellation()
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
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch {
                throw TranslationFailure(.network)
            }
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = String(data: data, encoding: .utf8) ?? ""
            if (200..<300).contains(code) {
                let content = try TranslationResponse.content(body, ollama: engine.ollama)
                let decoded = try MangaLettering.decode(raw: content, hints: hints)
                return MangaLettering.encode(MangaLettering.align(decoded, hints: hints))
            }
            let failure = TranslationResponse.httpError(code: code, body: body)
            let field = engine.ollama ? "think" : (engine.deepSeek ? "thinking" : "enable_thinking")
            if code == 400, disableThinking, failure.issue == .service, body.contains(field) {
                disableThinking = false
                continue
            }
            throw failure
        }
    }

    /// 逐页翻译漫画：页与页之间并发（兼容服务 3 路 / Ollama 串行），断点与失败标记共用 TranslationProgress。
    @discardableResult
    static func translatePages(
        pages: [String],
        initial: TranslationProgress,
        engine: TranslationEngine,
        rules: String,
        language: String,
        only: Int?,
        repair: MangaPlan? = nil,
        checkpoint: @escaping @MainActor (TranslationProgress) async -> Void
    ) async throws -> TranslationProgress {
        guard engine.ready else {
            throw TranslationFailure(.service, message: L10n.aiSetUpTheCurrentTranslation)
        }
        let targets: [Int]
        if let only {
            targets = pages.indices.contains(only) ? [only] : []
        } else {
            targets = pages.indices.filter { index in
                index >= initial.lines.count || initial.lines[index] == nil
            }
        }
        if targets.isEmpty { return initial }
        var progress = initial
        if progress.lines.count != pages.count {
            var lines = Array(progress.lines.prefix(pages.count))
            if lines.count < pages.count {
                lines.append(contentsOf: Array(repeating: nil, count: pages.count - lines.count))
            }
            progress.lines = lines
            progress.issues = progress.issues.filter { pages.indices.contains($0.key) }
        }
        let workers = min(engine.ollama ? 1 : maxWorkers, targets.count)
        var next = 0
        var stopped = false

        try await withThrowingTaskGroup(of: (Int, String?, TranslationIssue?).self) { group in
            func addNext() -> Bool {
                guard !stopped, next < targets.count else { return false }
                let index = targets[next]
                next += 1
                let pageURL = pages[index]
                let repairPlan = repair
                group.addTask {
                    do {
                        let fetched = try await fetchPage(pageURL)
                        let pending: [MangaBox]? = repairPlan?.gaps.isEmpty == false ? repairPlan?.gaps : nil
                        let hints: [MangaBox]
                        if let pending {
                            hints = pending
                        } else {
                            hints = try bubbleHints(data: fetched.data)
                        }
                        let raw = try await translatePage(
                            base64: fetched.data.base64EncodedString(),
                            mime: fetched.mime,
                            hints: hints,
                            engine: engine,
                            language: language,
                            rules: rules,
                            supplement: pending != nil
                        )
                        let line: String
                        if let repairPlan {
                            let decoded = try MangaLettering.decode(raw: raw)
                            let additions = decoded.filter { row in
                                guard let pending else { return true }
                                return pending.contains { $0.conflicts(row.box) }
                            }
                            let merged = MangaLettering.merge(repairPlan.placed, additions)
                            if merged.count == repairPlan.placed.count {
                                throw TranslationFailure(.format)
                            }
                            line = MangaLettering.encode(MangaLettering.merge(merged, repairPlan.skipped))
                        } else {
                            line = raw
                        }
                        return (index, line, nil)
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch let failure as TranslationFailure {
                        return (index, nil, failure.issue)
                    } catch {
                        if Task.isCancelled { throw CancellationError() }
                        return (index, nil, .service)
                    }
                }
                return true
            }

            var active = 0
            while active < workers, addNext() {
                active += 1
            }
            while let result = try await group.next() {
                active -= 1
                if Task.isCancelled {
                    group.cancelAll()
                    throw CancellationError()
                }
                let (index, line, issue) = result
                if progress.lines.indices.contains(index) {
                    progress.lines[index] = line
                    if line != nil {
                        progress.issues.removeValue(forKey: index)
                    } else {
                        let resolved = issue ?? .format
                        progress.issues[index] = resolved
                        if TranslationRunner.isStopIssue(resolved) {
                            // 认证、限流或服务/网络故障：不再发新页，未开始的页保持空白。
                            stopped = true
                        }
                    }
                    await checkpoint(progress)
                }
                while active < workers, addNext() {
                    active += 1
                }
            }
        }
        return progress
    }
}

/// 漫画翻译进度缓存（每页译文气泡 JSON + 失败标记；版本号与页面地址参与签名）。
enum MangaTranslationCache {
    private static func directory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("manga-translations", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func prepare() -> Bool {
        let dir = directory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return FileManager.default.isWritableFile(atPath: dir.path)
    }

    static func signature(pages: [String]) -> String {
        let raw = MangaLettering.version + "\n" + pages.joined(separator: "\n")
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    private static func file(illustId: Int64, pages: [String], lang: String, rules: String) -> URL {
        let langHash = AiTranslatorCore.stableHashHex(lang)
        let suffix = TranslationRules.cacheSuffix(rules)
        return directory().appendingPathComponent(
            "\(illustId)_\(signature(pages: pages))_\(langHash)\(suffix).json"
        )
    }

    static func load(
        illustId: Int64,
        pages: [String],
        lang: String,
        rules: String
    ) -> TranslationProgress? {
        let url = file(illustId: illustId, pages: pages, lang: lang, rules: rules)
        guard let text = try? String(contentsOf: url, encoding: .utf8),
              let progress = TranslationProgress.decode(text),
              progress.lines.count == pages.count else { return nil }
        return progress
    }

    @discardableResult
    static func save(
        illustId: Int64,
        pages: [String],
        lang: String,
        rules: String,
        progress: TranslationProgress
    ) -> Bool {
        let url = file(illustId: illustId, pages: pages, lang: lang, rules: rules)
        do {
            try progress.encode().write(to: url, atomically: true, encoding: .utf8)
            return true
        } catch {
            return false
        }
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
