import Foundation
import PexiovCore

/// 插画 / 小说评论区接口（对齐上游 `Comments.kt`）：
/// 读评论走公开网页 ajax（有网页 Cookie 也带上）；写评论/回复/贴纸/删除需要应用内网页登录态。
actor CommentsService {
    static let shared = CommentsService()

    private static let webBase = "https://www.pixiv.net"
    private var stampCache: [Int64: [StampSeries]] = [:]

    func roots(novel: Bool, id: Int64, offset: Int, limit: Int = 30) async throws -> CommentsPage {
        guard id > 0 else { throw PixivWebError(message: I18n.t("作品 ID 无效"), needLogin: false) }
        let kind = novel ? "novels" : "illusts"
        let key = novel ? "novel_id" : "illust_id"
        let lang = I18n.webAcceptLanguage()
        let url = "\(Self.webBase)/ajax/\(kind)/comments/roots?\(key)=\(id)&offset=\(max(offset, 0))&limit=\(max(limit, 1))&lang=\(PixivUrls.encode(lang))"
        let body = try await PixivWebSession.shared.getText(
            url,
            referer: Self.workURL(novel: novel, id: id),
            accept: "application/json",
            requireCookie: false
        )
        guard let page = CommentParsers.parseComments(body) else {
            throw PixivWebError(message: I18n.t("评论读取失败，晚点再试喵"), needLogin: false)
        }
        return page
    }

    func replies(novel: Bool, commentId: Int64, page: Int = 1) async throws -> CommentsPage {
        guard commentId > 0 else { throw PixivWebError(message: I18n.t("评论 ID 无效"), needLogin: false) }
        let kind = novel ? "novels" : "illusts"
        let url = "\(Self.webBase)/ajax/\(kind)/comments/replies?comment_id=\(commentId)&page=\(max(page, 1))"
        let body = try await PixivWebSession.shared.getText(
            url,
            referer: "\(Self.webBase)/",
            accept: "application/json",
            requireCookie: false
        )
        guard let result = CommentParsers.parseComments(body) else {
            throw PixivWebError(message: I18n.t("回复读取失败，晚点再试喵"), needLogin: false)
        }
        return result
    }

    func stampSeries(force: Bool = false) async throws -> [StampSeries] {
        let uid = await MainActor.run { AuthManager.shared.userId }
        if !force, let cached = stampCache[uid] { return cached }
        let body = try await PixivWebSession.shared.getText(
            "\(Self.webBase)/touch/ajax/user/self/status",
            referer: "\(Self.webBase)/",
            accept: "application/json",
            requireCookie: true
        )
        let list = CommentParsers.parseStamps(body)
        guard !list.isEmpty else {
            throw PixivWebError(
                message: I18n.t("没读到贴纸清单，重新用应用内网页登录一次试试喵"),
                needLogin: true
            )
        }
        stampCache[uid] = list
        return list
    }

    func postText(novel: Bool, id: Int64, text: String, parentId: Int64? = nil) async throws {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id > 0 else { throw PixivWebError(message: I18n.t("作品 ID 无效"), needLogin: false) }
        guard !body.isEmpty else { throw PixivWebError(message: I18n.t("评论内容不能为空喵"), needLogin: false) }
        guard body.count <= CommentParsers.maxLength else {
            throw PixivWebError(message: I18n.f("评论最多 {0} 个字喵", String(CommentParsers.maxLength)), needLogin: false)
        }
        let path = novel ? "/novel/rpc/post_comment.php" : "/rpc/post_comment.php"
        try await PixivWebSession.shared.postForm(
            path: path,
            referer: Self.workURL(novel: novel, id: id),
            mapFailure: Self.commentFailureMessage
        ) { uid in
            var fields: [String: String] = [
                "type": "comment",
                "author_user_id": String(uid),
                "comment": body,
            ]
            if novel { fields["novel_id"] = String(id) } else { fields["illust_id"] = String(id) }
            if let parentId, parentId > 0 { fields["parent_id"] = String(parentId) }
            return fields
        }
    }

    func postStamp(novel: Bool, id: Int64, stampId: String, parentId: Int64? = nil) async throws {
        let stamp = stampId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id > 0, !stamp.isEmpty else { throw PixivWebError(message: I18n.t("贴纸无效"), needLogin: false) }
        let path = novel ? "/novel/rpc/post_comment.php" : "/rpc/post_comment.php"
        try await PixivWebSession.shared.postForm(
            path: path,
            referer: Self.workURL(novel: novel, id: id),
            mapFailure: Self.commentFailureMessage
        ) { uid in
            var fields: [String: String] = [
                "type": "stamp",
                "author_user_id": String(uid),
                "stamp_id": stamp,
            ]
            if novel { fields["novel_id"] = String(id) } else { fields["illust_id"] = String(id) }
            if let parentId, parentId > 0 { fields["parent_id"] = String(parentId) }
            return fields
        }
    }

    func delete(novel: Bool, workId: Int64, commentId: Int64) async throws {
        guard workId > 0, commentId > 0 else { throw PixivWebError(message: I18n.t("评论 ID 无效"), needLogin: false) }
        let path = novel ? "/novel/rpc_delete_comment.php" : "/rpc_delete_comment.php"
        try await PixivWebSession.shared.postForm(
            path: path,
            referer: Self.workURL(novel: novel, id: workId),
            mapFailure: Self.commentFailureMessage
        ) { _ in
            ["i_id": String(workId), "del_id": String(commentId)]
        }
    }

    nonisolated static func workURL(novel: Bool, id: Int64) -> String {
        novel
            ? "\(webBase)/novel/show.php?id=\(id)"
            : "\(webBase)/artworks/\(id)"
    }

    nonisolated static func commentFailureMessage(code: Int, message: String) -> (String, Bool) {
        let msg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if code != 429, !WebFailureMapping.isLoginExpired(msg),
           msg.contains("コメント本文") || msg.contains("入力してください") {
            return (I18n.t("评论内容不能为空喵"), false)
        }
        return WebFailureMapping.generic(
            code: code,
            message: message,
            rateLimit: I18n.t("评论发太快了，歇一会儿再试喵"),
            badRequestFallback: I18n.t("评论没发出去，可能被限制了喵")
        )
    }
}
