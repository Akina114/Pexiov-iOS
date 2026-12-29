import Foundation
import PexiovCore

/// 账号收藏接口（对应原版 `data/BookmarkApi.kt`）：
/// 读取收藏详情、分页拉取公开/私密收藏与标签、写前写后复核的收藏变更。
actor BookmarkService {
    static let shared = BookmarkService()

    private let session = AppHTTP.session
    private static let base = "https://app-api.pixiv.net"
    private static let appUA = AuthCore.appUA

    private func currentOwner() async -> Int64 {
        await MainActor.run {
            let auth = AuthManager.shared
            return auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
        }
    }

    private func checkOwner(_ account: Int64) async throws {
        guard account > 0 else { throw PixivError.message(L10n.commonSignInToPixivFirst) }
        let owner = await currentOwner()
        guard owner == account else { throw PixivError.message(L10n.commonAccountChangedOrSignedOut) }
    }

    private func token(for account: Int64) async throws -> String {
        try await checkOwner(account)
        guard let token = await AuthManager.shared.accessToken() else {
            throw PixivError.message(L10n.commonSignInExpiredPleaseSign)
        }
        try await checkOwner(account)
        return token
    }

    private func requestData(account: Int64, url: URL, form: [String: String]? = nil) async throws -> Data {
        let token = try await token(for: account)
        var request = URLRequest(url: url)
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue(AppHTTP.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let form {
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(AuthCore.formEncode(form).utf8)
        }
        let (data, response) = try await session.data(for: request)
        try await checkOwner(account)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw PixivError.http(code) }
        return data
    }

    func works(account: Int64, query: BookmarkQuery, cursor: BookmarkCursor?) async throws -> BookmarkWorksPage {
        guard !query.listTags, query.owner == account else { throw BookmarkError.invalidQuery }
        let url = try query.url(cursor: cursor)
        let data = try await requestData(account: account, url: url)
        let body = String(data: data, encoding: .utf8) ?? ""
        return try BookmarkParsers.parseWorksPage(body, query: query, current: cursor)
    }

    func tags(account: Int64, query: BookmarkQuery, cursor: BookmarkCursor?) async throws -> BookmarkTagsPage {
        guard query.listTags, query.owner == account else { throw BookmarkError.invalidQuery }
        let url = try query.url(cursor: cursor)
        let data = try await requestData(account: account, url: url)
        let body = String(data: data, encoding: .utf8) ?? ""
        return try BookmarkParsers.parseTagsPage(body, query: query, current: cursor)
    }

    func detail(account: Int64, id: Int64) async throws -> BookmarkDetail {
        guard id > 0 else { throw BookmarkError.invalidQuery }
        guard let url = URL(string: "\(Self.base)/v2/illust/bookmark/detail?illust_id=\(id)") else {
            throw BookmarkError.invalidQuery
        }
        let data = try await requestData(account: account, url: url)
        let body = String(data: data, encoding: .utf8) ?? ""
        return try BookmarkParsers.parseDetail(body)
    }

    /// 写前复核并发编辑，写后确认服务端实际保存了可见性和所有标签。失败后由用户重读，绝不回退到公开。
    func change(account: Int64, id: Int64, original: BookmarkSelection?, target: BookmarkSelection?) async throws {
        guard original != target else { throw PixivError.message(L10n.bookmarkNoChangesToBookmark) }
        let before = try await detail(account: account, id: id).saved
        guard before == original else {
            throw PixivError.message(L10n.bookmarkBookmarkChangedOnAnotherDevice)
        }
        let form = try BookmarkParsers.form(id: id, target: target)
        let path = target == nil ? "/v1/illust/bookmark/delete" : "/v2/illust/bookmark/add"
        guard let url = URL(string: Self.base + path) else { throw BookmarkError.invalidQuery }
        let data = try await requestData(account: account, url: url, form: form)
        try Self.checkWriteResponse(data)
        let after = try await detail(account: account, id: id).saved
        guard after == target else {
            throw PixivError.message(L10n.bookmarkBookmarkChangeUnconfirmedReloadAnd)
        }
    }

    private static func checkWriteResponse(_ data: Data) throws {
        guard !data.isEmpty,
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        guard let error = root["error"], !(error is NSNull) else { return }
        if let flag = error as? Bool, !flag { return }
        if let text = error as? String, text.isEmpty || text.lowercased() == "false" { return }
        throw PixivError.message(L10n.bookmarkBookmarkRequestFailed)
    }
}
