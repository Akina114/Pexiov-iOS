import Foundation
import PexiovCore

/// 珍藏册抓取（对应原版 `data/CollectionApi.kt`）：官方只在网页端提供 ajax 接口，匿名可用。
actor CollectionService {
    static let shared = CollectionService()

    private let session = AppHTTP.session
    private static let desktopUA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"

    private func fetch(_ url: URL) async -> String {
        var request = URLRequest(url: url)
        request.setValue(Self.desktopUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.pixiv.net/", forHTTPHeaderField: "Referer")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return ""
            }
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }

    func search(tags: [String], offset: Int) async -> [CollectionItem] {
        guard let url = CollectionParsers.searchURL(tags: tags, offset: offset) else { return [] }
        return CollectionParsers.parseSearch(await fetch(url))
    }

    func detail(id: String) async -> [CollectionWork] {
        guard let url = URL(string: "https://www.pixiv.net/collections/\(id)") else { return [] }
        return CollectionParsers.parseDetail(await fetch(url))
    }

    func recommendedTags() async -> [String] {
        guard let url = URL(string: "https://www.pixiv.net/ajax/collections/search/recommended_tags") else {
            return []
        }
        return CollectionParsers.parseRecommendedTags(await fetch(url))
    }
}
