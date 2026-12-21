import Foundation
import PexiovCore

/// pixivision 抓取（对应原版 `data/PixivisionApi.kt` / `ArticleHtml.kt`）：
/// 站点按 UA 分流，必须用桌面 UA 才返回服务端渲染的完整卡片与正文。
actor PixivisionService {
    static let shared = PixivisionService()

    private let session = AppHTTP.session
    private static let desktopUA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"

    static func langCode() -> String {
        let locale = LanguageSettings.shared.resolvedLocale
        let language = locale.language.languageCode?.identifier ?? "en"
        let region = locale.region?.identifier ?? ""
        if language == "ja" { return "ja" }
        if language == "zh" {
            return (region == "TW" || region == "HK" || region == "MO") ? "zh-tw" : "zh"
        }
        return "en"
    }

    func list(limit: Int = 10) async -> [PixivisionItem] {
        let lang = Self.langCode()
        guard let url = URL(string: "https://www.pixivision.net/\(lang)/") else { return [] }
        guard let html = await fetchHTML(url) else { return [] }
        return PixivisionParsers.parseList(html, lang: lang, limit: limit)
    }

    func fetchArticle(url: String) async -> ArticleContent? {
        guard let target = URL(string: url), let html = await fetchHTML(target) else { return nil }
        return ArticleHtmlParser.parseArticle(html: html, url: url)
    }

    private func fetchHTML(_ url: URL) async -> String? {
        var request = URLRequest(url: url)
        request.setValue(Self.desktopUA, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }
}
