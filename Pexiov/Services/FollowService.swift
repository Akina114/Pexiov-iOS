import Foundation
import PexiovCore

/// 关注动态与关注画师列表接口（对应原版 `FollowFeed.kt` / 关注列表接口）。
actor FollowService {
    static let shared = FollowService()

    private let session = AppHTTP.session
    private static let appUA = AuthCore.appUA

    private func currentOwner() async -> Int64 {
        await MainActor.run {
            let auth = AuthManager.shared
            return auth.isLoggedIn && auth.userId > 0 ? auth.userId : 0
        }
    }

    private func token(for account: Int64) async throws -> String {
        guard account > 0 else { throw PixivError.message(I18n.t("请先登录 pixiv")) }
        guard await currentOwner() == account else {
            throw PixivError.message(I18n.t("账号已切换或已退出登录"))
        }
        guard let token = await AuthManager.shared.accessToken() else {
            throw PixivError.message(I18n.t("登录已失效，请重新登录"))
        }
        guard await currentOwner() == account else {
            throw PixivError.message(I18n.t("账号已切换或已退出登录"))
        }
        return token
    }

    private func get(account: Int64, urlString: String) async throws -> String {
        let token = try await token(for: account)
        guard let url = URL(string: urlString) else { throw PixivError.message(I18n.t("地址无效")) }
        var request = URLRequest(url: url)
        request.setValue(Self.appUA, forHTTPHeaderField: "User-Agent")
        request.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard await currentOwner() == account else {
            throw PixivError.message(I18n.t("账号已切换或已退出登录"))
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw PixivError.http(code) }
        return String(data: data, encoding: .utf8) ?? ""
    }

    func feed(account: Int64, offset: Int) async throws -> FeedPage {
        guard let url = FollowFeedParsers.url(offset: offset) else {
            throw PixivError.message(I18n.t("页码无效"))
        }
        let body = try await get(account: account, urlString: url)
        return try FollowFeedParsers.parse(body, offset: offset)
    }

    func following(account: Int64, visibility: FollowVisibility, offset: Int) async throws -> FollowingPage {
        guard let url = FollowingParsers.url(owner: account, visibility: visibility, offset: offset) else {
            throw PixivError.message(I18n.t("页码无效"))
        }
        let body = try await get(account: account, urlString: url)
        return try FollowingParsers.parse(body, owner: account, visibility: visibility, offset: offset)
    }
}
