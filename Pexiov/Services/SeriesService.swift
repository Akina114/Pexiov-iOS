import Foundation
import PexiovCore

/// 系列目录接口（对应原版 `data/SeriesApi.kt`）：只向 app-api 同源同系列地址发送登录态分页请求。
actor SeriesService {
    static let shared = SeriesService()

    private let session = AppHTTP.session
    private static let appUA = AuthCore.appUA

    private func currentOwner() async -> Int64 {
        await MainActor.run {
            let auth = AuthManager.shared
            return auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
        }
    }

    private func checkOwner(_ account: Int64) async throws {
        guard account > 0 else { throw SeriesError.loginRequired }
        let owner = await currentOwner()
        guard owner == account else { throw PixivError.message(L10n.commonAccountChangedOrSignedOut) }
    }

    func load(
        account: Int64,
        ref: SeriesRef,
        filter: SeriesFilter,
        cursor: String? = nil
    ) async throws -> SeriesPage {
        try await checkOwner(account)
        guard let token = await AuthManager.shared.accessToken() else {
            throw SeriesError.loginRequired
        }
        let url = try SeriesUrl.url(ref: ref, cursor: cursor)
        try await checkOwner(account)
        var request = URLRequest(url: url)
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        try await checkOwner(account)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw SeriesError.loginRequired }
        guard (200..<300).contains(code) else { throw PixivError.http(code) }
        let body = String(data: data, encoding: .utf8) ?? ""
        return try SeriesParsers.parse(ref: ref, body: body, filter: filter)
    }

    /// 仅在小说缺少最新篇时续查（不缓存整本目录）。
    func resolveLatest(account: Int64, page: SeriesPage, filter: SeriesFilter) async throws -> SeriesPage {
        var current = page
        var seen = Set<String>()
        while !current.latestResolved {
            guard let cursor = current.nextUrl else {
                throw SeriesError.invalidResponse(L10n.seriesSeriesListIsMissingThe)
            }
            guard seen.count < 100, seen.insert(cursor).inserted else {
                throw SeriesError.invalidResponse(L10n.seriesInvalidSeriesPage)
            }
            let next = try await load(account: account, ref: page.ref, filter: filter, cursor: cursor)
            guard next.ref.key == page.ref.key else {
                throw SeriesError.invalidResponse(L10n.seriesSeriesPaginationMismatch)
            }
            current = next
        }
        var copy = page
        copy.latest = current.latest
        copy.latestResolved = true
        return copy
    }
}
