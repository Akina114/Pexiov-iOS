import Foundation
import PexiovCore

/// 插画 / 小说评论区接口（对齐上游 `Comments.kt`）：
/// 读评论走公开网页 ajax（有网页 Cookie 也带上）；写评论/回复/贴纸/删除需要应用内网页登录态。
actor CommentsService {
    static let shared = CommentsService()

    private struct StampCacheKey: Hashable {
        let uid: Int64
        let language: ResolvedLanguage
    }

    private static let webBase = PixivUrls.webBase
    private let languageSettings: LanguageSettings
    private let currentUid: @Sendable () async -> Int64
    private let fetchStampBody: @Sendable () async throws -> String
    private var stampCache: [StampCacheKey: [StampSeries]] = [:]

    init(
        languageSettings: LanguageSettings = .shared,
        currentUid: @escaping @Sendable () async -> Int64 = { await MainActor.run { AuthManager.shared.userId } },
        fetchStampBody: @escaping @Sendable () async throws -> String = {
            try await PixivWebSession.shared.getText(
                PixivUrls.userSelfStatusWeb,
                referer: "\(PixivUrls.webBase)/",
                accept: "application/json",
                requireCookie: true
            )
        }
    ) {
        self.languageSettings = languageSettings
        self.currentUid = currentUid
        self.fetchStampBody = fetchStampBody
    }

    func roots(novel: Bool, id: Int64, offset: Int, limit: Int = 30) async throws -> CommentsPage {
        guard id > 0 else { throw PixivWebError(message: L10n.commentInvalidArtworkId, needLogin: false) }
        let kind = novel ? "novels" : "illusts"
        let key = novel ? "novel_id" : "illust_id"
        let lang = AppHTTP.acceptLanguage
        let url = "\(Self.webBase)/ajax/\(kind)/comments/roots?\(key)=\(id)&offset=\(max(offset, 0))&limit=\(max(limit, 1))&lang=\(PixivUrls.encode(lang))"
        let body = try await PixivWebSession.shared.getText(
            url,
            referer: Self.workURL(novel: novel, id: id),
            accept: "application/json",
            requireCookie: false
        )
        guard let page = CommentParsers.parseComments(body) else {
            throw PixivWebError(message: L10n.commentFailedToLoadCommentsTry, needLogin: false)
        }
        return page
    }

    func replies(novel: Bool, commentId: Int64, page: Int = 1) async throws -> CommentsPage {
        guard commentId > 0 else { throw PixivWebError(message: L10n.commentInvalidCommentId, needLogin: false) }
        let kind = novel ? "novels" : "illusts"
        let url = "\(Self.webBase)/ajax/\(kind)/comments/replies?comment_id=\(commentId)&page=\(max(page, 1))"
        let body = try await PixivWebSession.shared.getText(
            url,
            referer: "\(Self.webBase)/",
            accept: "application/json",
            requireCookie: false
        )
        guard let result = CommentParsers.parseComments(body) else {
            throw PixivWebError(message: L10n.commentFailedToLoadRepliesTry, needLogin: false)
        }
        return result
    }

    func stampSeries(force: Bool = false) async throws -> [StampSeries] {
        let uid = await currentUid()
        let language = languageSettings.currentResolved
        let key = StampCacheKey(uid: uid, language: language)
        if !force, let cached = stampCache[key] { return cached }
        let body = try await fetchStampBody()
        let list = CommentParsers.parseStamps(body)
        guard !list.isEmpty else {
            throw PixivWebError(
                message: L10n.commentCouldNotReadStampsTry,
                needLogin: true
            )
        }
        stampCache[key] = list
        return list
    }

    func postText(novel: Bool, id: Int64, text: String, parentId: Int64? = nil) async throws {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id > 0 else { throw PixivWebError(message: L10n.commentInvalidArtworkId, needLogin: false) }
        guard !body.isEmpty else { throw PixivWebError(message: L10n.commentCommentCannotBeEmpty, needLogin: false) }
        guard body.count <= CommentParsers.maxLength else {
            throw PixivWebError(message: L10n.commentCommentsCanBeAtMost(CommentParsers.maxLength), needLogin: false)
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
        guard id > 0, !stamp.isEmpty else { throw PixivWebError(message: L10n.commentInvalidStamp, needLogin: false) }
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
        guard workId > 0, commentId > 0 else { throw PixivWebError(message: L10n.commentInvalidCommentId, needLogin: false) }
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
        novel ? PixivUrls.novelPage(id) : PixivUrls.artworkPage(id)
    }

    nonisolated static func commentFailureMessage(code: Int, message: String) -> (String, Bool) {
        let msg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = msg.lowercased()
        if code != 429, !WebFailureMapping.isLoginExpired(msg),
           msg.contains("コメント本文") || msg.contains("入力してください")
            || msg.contains("评论内容") || msg.contains("留言內容") || msg.contains("请输入") || msg.contains("請輸入")
            || lower.contains("enter a comment") || lower.contains("comment is required") || lower.contains("comment text") {
            return (L10n.commentCommentCannotBeEmpty, false)
        }
        return WebFailureMapping.generic(
            code: code,
            message: message,
            rateLimit: L10n.commentCommentsSentTooFastWait,
            badRequestFallback: L10n.commentCommentWasNotPostedIt
        )
    }
}
