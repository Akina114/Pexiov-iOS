import Foundation

/// pixiv 各接口 JSON 响应的纯解析函数：只依赖 Foundation，可直接单测。
/// 数组缺失 / 结构不符时返回空列表或 nil，不抛异常（字段缺省按 0 / 空串处理）。
public enum PixivParsers {

    /// app-api `/v1/user/follow/detail` 的 `is_followed`；非 JSON、缺失或类型不符返回 nil。
    public static func parseIsFollowing(_ body: String) -> Bool? {
        guard let root = parseObject(body), let value = root["is_followed"] else { return nil }
        return value as? Bool
    }

    /// 网页排行 `ranking.php?format=json` 的 `contents`。
    public static func parseRankingWeb(_ body: String) -> [Illust] {
        guard let root = parseObject(body),
              let contents = root["contents"] as? [Any] else { return [] }
        return contents.compactMap { element in
            guard let obj = element as? [String: Any] else { return nil }
            return Illust(
                rank: intOrZero(obj, "rank"),
                id: longOrZero(obj, "illust_id"),
                title: stringOrEmpty(obj, "title"),
                userName: stringOrEmpty(obj, "user_name"),
                userId: longOrZero(obj, "user_id"),
                tags: stringArray(obj["tags"]) ?? [],
                width: intOrZero(obj, "width"),
                height: intOrZero(obj, "height"),
                viewCount: intOrZero(obj, "view_count"),
                thumbUrl: stringOrEmpty(obj, "url"),
                bookmarkCount: intOrZero(obj, "bookmark_count"),
                type: intOrZero(obj, "illust_type"),
                pageCount: max(flexIntOr(obj, "illust_page_count", 1), 1)
            )
        }
    }

    /// app-api 通用 `illusts` 数组（排行 / 推荐 / 相关 / 收藏 / 搜索）。
    public static func parseAppRanking(_ body: String) -> [Illust] {
        parseAppIllusts(body)
    }

    /// 推荐接口响应：`illusts` + 翻页游标 `next_url`（缺失 / 空串 / null 视为到底）。
    public static func parseRecommendBatch(_ body: String) -> RecommendBatch {
        guard let root = parseObject(body) else { return RecommendBatch(items: [], nextUrl: nil) }
        var next: String?
        if let raw = root["next_url"], !(raw is NSNull), let s = raw as? String,
           !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            next = s
        }
        return RecommendBatch(items: parseAppIllusts(body), nextUrl: next)
    }

    private static func parseAppIllusts(_ body: String) -> [Illust] {
        guard let root = parseObject(body),
              let illusts = root["illusts"] as? [Any] else { return [] }
        return illusts.enumerated().compactMap { index, element in
            guard let obj = element as? [String: Any] else { return nil }
            return parseAppIllust(obj, rank: index + 1)
        }
    }

    /// app-api 单条作品对象（排行 / 推荐 / 相关 / 收藏 / 序列 / 搜索共用）。
    public static func parseAppIllust(_ obj: [String: Any], rank: Int = 1) -> Illust {
        let images = obj["image_urls"] as? [String: Any]
        let user = obj["user"] as? [String: Any]
        let tagNames: [String] = (obj["tags"] as? [Any])?.compactMap { el in
            guard let tagObj = el as? [String: Any], let name = tagObj["name"], !(name is NSNull) else {
                return nil
            }
            return stringValue(name)
        } ?? []
        let typeValue: Int
        switch stringOrEmpty(obj, "type") {
        case "manga": typeValue = 1
        case "ugoira": typeValue = 2
        default: typeValue = intOrZero(obj, "illustType")
        }
        let series = obj["series"] as? [String: Any]
        let medium = images.map { stringOrEmpty($0, "medium") } ?? ""
        let square = images.map { stringOrEmpty($0, "square_medium") } ?? ""
        return Illust(
            rank: rank,
            id: longOrZero(obj, "id"),
            title: stringOrEmpty(obj, "title"),
            userName: user.map { stringOrEmpty($0, "name") } ?? "",
            userId: user.map { longOrZero($0, "id") } ?? 0,
            tags: tagNames,
            width: intOrZero(obj, "width"),
            height: intOrZero(obj, "height"),
            viewCount: intOrZero(obj, "total_view"),
            thumbUrl: medium.isEmpty ? square : medium,
            bookmarkCount: intOrZero(obj, "total_bookmarks"),
            type: typeValue,
            pageCount: max(flexIntOr(obj, "page_count", flexIntOr(obj, "pageCount", 1)), 1),
            xRestrict: intOrZero(obj, "x_restrict"),
            aiType: flexIntOr(obj, "illust_ai_type", intOrZero(obj, "ai_type")),
            createDate: stringOrEmpty(obj, "create_date"),
            seriesId: series.map { longOrZero($0, "id") } ?? 0,
            seriesTitle: series.map { stringOrEmpty($0, "title") } ?? "",
            seriesOrder: series.map { intOrZero($0, "order") } ?? 0
        )
    }

    /// 网页搜索 `ajax/search/artworks/{q}` 的 `body.illustManga.data`（无浏览量，收藏数可能缺失）。
    public static func parseWebSearch(_ body: String) -> [Illust] {
        guard let root = parseObject(body),
              let bodyObj = root["body"] as? [String: Any],
              let illustManga = bodyObj["illustManga"] as? [String: Any],
              let data = illustManga["data"] as? [Any] else { return [] }
        return data.enumerated().compactMap { index, element in
            guard let obj = element as? [String: Any] else { return nil }
            return Illust(
                rank: index + 1,
                id: Int64(stringOrEmpty(obj, "id")) ?? 0,
                title: stringOrEmpty(obj, "title"),
                userName: stringOrEmpty(obj, "userName"),
                userId: Int64(stringOrEmpty(obj, "userId")) ?? 0,
                tags: (obj["tags"] as? [Any])?.compactMap { el -> String? in
                    guard !(el is NSNull) else { return nil }
                    return stringValue(el)
                } ?? [],
                width: intOrZero(obj, "width"),
                height: intOrZero(obj, "height"),
                viewCount: 0,
                thumbUrl: stringOrEmpty(obj, "url"),
                bookmarkCount: intOrZero(obj, "bookmarkCount"),
                type: intOrZero(obj, "illustType"),
                pageCount: max(flexIntOr(obj, "pageCount", 1), 1),
                xRestrict: intOrZero(obj, "xRestrict"),
                aiType: intOrZero(obj, "aiType")
            )
        }
    }

    /// 网页作品详情 `ajax/illust/{id}`：`tags` 是对象 `{ tags: [{ tag }] }`，不是数组。
    public static func parseWebIllust(_ body: String) -> Illust? {
        guard let root = parseObject(body),
              let b = root["body"] as? [String: Any] else { return nil }
        guard let id = Int64(stringOrEmpty(b, "id")), id != 0 else { return nil }
        let tagNodes = (b["tags"] as? [String: Any])?["tags"] as? [Any]
        let tags: [String]
        if let tagArr = tagNodes {
            tags = tagArr.compactMap { el -> String? in
                guard let tagObj = el as? [String: Any] else { return nil }
                let tag = stringOrEmpty(tagObj, "tag")
                return tag.isEmpty ? nil : tag
            }
        } else {
            tags = []
        }
        let tagTranslations = parseTagTranslations(tagNodes)
        let urls = b["urls"] as? [String: Any]
        let series = b["seriesNavData"] as? [String: Any]
        let prev = series?["prev"] as? [String: Any]
        let next = series?["next"] as? [String: Any]
        return Illust(
            rank: 1,
            id: id,
            title: stringOrEmpty(b, "title"),
            userName: stringOrEmpty(b, "userName"),
            userId: Int64(stringOrEmpty(b, "userId")) ?? 0,
            tags: tags,
            width: intOrZero(b, "width"),
            height: intOrZero(b, "height"),
            viewCount: intOrZero(b, "viewCount"),
            thumbUrl: urls.map { stringOrEmpty($0, "thumb") } ?? "",
            bookmarkCount: intOrZero(b, "bookmarkCount"),
            type: intOrZero(b, "illustType"),
            pageCount: max(flexIntOr(b, "pageCount", 1), 1),
            xRestrict: intOrZero(b, "xRestrict"),
            aiType: intOrZero(b, "aiType"),
            likeCount: intOrZero(b, "likeCount"),
            createDate: stringOrEmpty(b, "createDate"),
            comment: stringOrEmpty(b, "illustComment"),
            seriesId: series.map { longOrZero($0, "seriesId") > 0 ? longOrZero($0, "seriesId") : longOrZero($0, "id") } ?? 0,
            seriesTitle: series.map { stringOrEmpty($0, "title") } ?? "",
            seriesOrder: series.map { intOrZero($0, "order") } ?? 0,
            seriesPrevId: prev.map { Int64(stringOrEmpty($0, "id")) ?? 0 } ?? 0,
            seriesNextId: next.map { Int64(stringOrEmpty($0, "id")) ?? 0 } ?? 0,
            tagTranslations: tagTranslations
        )
    }

    /// 网页详情每条标签自带 `translation`（键名固定为 en，内容随 Accept-Language 本地化）。
    private static func parseTagTranslations(_ nodes: [Any]?) -> [String: String] {
        guard let nodes else { return [:] }
        var out: [String: String] = [:]
        for element in nodes {
            guard let obj = element as? [String: Any] else { continue }
            let tag = stringOrEmpty(obj, "tag")
            guard !tag.isEmpty, let tr = obj["translation"] as? [String: Any] else { continue }
            var value = ""
            for key in ["zh", "zh_tw", "zh-CN", "en"] {
                if let raw = tr[key] as? String, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    break
                }
            }
            if value.isEmpty {
                for (_, raw) in tr {
                    if let s = raw as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        value = s.trimmingCharacters(in: .whitespacesAndNewlines)
                        break
                    }
                }
            }
            if !value.isEmpty, value != tag { out[tag] = value }
        }
        return out
    }

    /// 网页搜索响应里的作品总数 `body.illustManga.total`。
    public static func parseWebSearchTotal(_ body: String) -> Int {
        guard let root = parseObject(body),
              let b = root["body"] as? [String: Any],
              let illustManga = b["illustManga"] as? [String: Any] else { return 0 }
        return intOrZero(illustManga, "total")
    }

    /// 热门标签 `trending-tags/illust` 的 `trend_tags[].tag`。
    public static func parseTrendingTags(_ body: String) -> [String] {
        parseTrendingTagPreviews(body).map(\.tag)
    }

    /// 热门标签自带的预览图：`trend_tags[].illust/novel/manga.image_urls`，取最大可用尺寸。
    public static func parseTrendingTagPreviews(_ body: String) -> [TrendingTagPreview] {
        guard let root = parseObject(body),
              let tags = root["trend_tags"] as? [Any] else { return [] }
        return tags.compactMap { element in
            guard let obj = element as? [String: Any], let value = obj["tag"], !(value is NSNull) else {
                return nil
            }
            let tag = stringValue(value)
            guard !tag.isEmpty else { return nil }
            let work = ["illust", "novel", "manga"]
                .compactMap { obj[$0] as? [String: Any] }
                .first { $0["image_urls"] is [String: Any] }
            guard let work, let images = work["image_urls"] as? [String: Any] else {
                return TrendingTagPreview(tag: tag, thumbUrl: "", rating: 0)
            }
            let url = ["px_540", "px_360", "px_170", "px_128", "px_64"]
                .map { stringOrEmpty(images, $0) }
                .first { !$0.isEmpty } ?? ""
            return TrendingTagPreview(tag: tag, thumbUrl: url, rating: previewRating(work))
        }
    }

    /// 用户搜索 `v1/search/user` 的 `user_previews[].user`。
    public static func parseUserPreviews(_ body: String) -> [PixivUser] {
        guard let root = parseObject(body),
              let previews = root["user_previews"] as? [Any] else { return [] }
        return previews.compactMap { el in
            guard let obj = el as? [String: Any],
                  let user = obj["user"] as? [String: Any] else { return nil }
            let images = user["profile_image_urls"] as? [String: Any]
            let followed: Bool?
            if let raw = user["is_followed"], !(raw is NSNull), let value = raw as? Bool {
                followed = value
            } else {
                followed = nil
            }
            return PixivUser(
                userId: longOrZero(user, "id"),
                name: stringOrEmpty(user, "name"),
                avatarUrl: images.map {
                    let medium = stringOrEmpty($0, "medium")
                    return medium.isEmpty ? stringOrEmpty($0, "px_170x170") : medium
                } ?? "",
                account: stringOrEmpty(user, "account"),
                previews: previewThumbs(obj),
                isFollowed: followed
            )
        }
    }

    /// 推荐用户 `v1/user/recommended`：`user_previews[]` + `next_url`。
    public static func parseRecommendedUsers(_ body: String) -> UserBatch {
        guard let root = parseObject(body) else { return UserBatch(items: [], nextUrl: nil) }
        var next: String?
        if let raw = root["next_url"], !(raw is NSNull), let value = raw as? String,
           !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            next = value
        }
        var seen = Set<Int64>()
        let users = parseUserPreviews(body).filter { seen.insert($0.userId).inserted }
        return UserBatch(items: users, nextUrl: next)
    }

    /// `user_previews[]` 里的作品缩略图：插画优先，其次小说；最多 3 张。
    private static func previewThumbs(_ obj: [String: Any]) -> [UserPreviewThumb] {
        func thumbs(_ key: String) -> [UserPreviewThumb] {
            guard let array = obj[key] as? [Any] else { return [] }
            return array.compactMap { element in
                guard let work = element as? [String: Any],
                      let images = work["image_urls"] as? [String: Any] else { return nil }
                let url = ["medium", "square_medium", "large"]
                    .map { stringOrEmpty(images, $0) }
                    .first { !$0.isEmpty } ?? stringOrEmpty(work, "url")
                guard !url.isEmpty else { return nil }
                return UserPreviewThumb(url: url, rating: previewRating(work))
            }
        }
        var seen = Set<String>()
        return (thumbs("illusts") + thumbs("novels"))
            .filter { seen.insert($0.url).inserted }
            .prefix(3)
            .map { $0 }
    }

    /// 预览作品分级：`x_restrict` 优先，缺省时退回 R-18 / R-18G 标签。
    private static func previewRating(_ obj: [String: Any]) -> Int {
        let restrict = max(intOrZero(obj, "x_restrict"), intOrZero(obj, "xRestrict"))
        if restrict > 0 { return restrict }
        let tags = (obj["tags"] as? [Any])?.compactMap { element -> String? in
            if let name = element as? String { return name }
            guard let row = element as? [String: Any] else { return nil }
            return stringOrEmpty(row, "name")
        } ?? []
        if tags.contains(where: { $0.caseInsensitiveCompare("R-18G") == .orderedSame }) { return 2 }
        if tags.contains(where: { $0.caseInsensitiveCompare("R-18") == .orderedSame }) { return 1 }
        return 0
    }

    /// 画师主页资料 `ajax/user/{id}?full=1` 的 `body`。
    public static func parseUserProfile(_ body: String) -> UserProfile? {
        guard let root = parseObject(body),
              let b = root["body"] as? [String: Any] else { return nil }
        guard let id = Int64(stringOrEmpty(b, "userId")), id != 0 else { return nil }
        let comment = stringOrEmpty(b, "comment")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let followed: Bool
        if let raw = b["isFollowed"], !(raw is NSNull), let v = raw as? Bool {
            followed = v
        } else {
            followed = false
        }
        return UserProfile(
            userId: id,
            name: stringOrEmpty(b, "name"),
            avatarUrl: stringOrEmpty(b, "image"),
            comment: comment,
            isFollowed: followed,
            following: intOrZero(b, "following"),
            illustCount: intOrZero(b, "illusts")
        )
    }

    /// 画师作品索引摘要：`ajax/user/{id}/profile/all` 的 `body.illusts` / `manga` / `novels`。
    /// 公开资料接口不返回作品数，这里直接数索引键，避免头部「作品 N」只显示已加载页数。
    public static func parseUserWorkSummary(_ body: String) -> UserWorkSummary? {
        guard let root = parseObject(body),
              let b = root["body"] as? [String: Any] else { return nil }
        let illusts = (b["illusts"] as? [String: Any])?.count ?? 0
        let manga = (b["manga"] as? [String: Any])?.count ?? 0
        let novels = b["novels"] as? [String: Any] ?? [:]
        let novelIds = novels.keys.compactMap { Int64($0) }.sorted(by: >)
        return UserWorkSummary(illustCount: illusts + manga, novelIds: novelIds)
    }

    /// 自己的资料：`v2/user/detail` 的 `user` + `profile`。
    public static func parseMyProfile(
        _ body: String,
        fallbackUserId: Int64 = 0,
        fallbackName: String = ""
    ) -> MyProfile? {
        guard let root = parseObject(body) else { return nil }
        let bodyObj = (root["body"] as? [String: Any]) ?? root
        guard let user = bodyObj["user"] as? [String: Any] else { return nil }
        let uid = longOrZero(user, "id")
        let profile = bodyObj["profile"] as? [String: Any]
        let images = user["profile_image_urls"] as? [String: Any]
        let medium = images.map { stringOrEmpty($0, "medium") } ?? ""
        let square = images.map { stringOrEmpty($0, "px_170x170") } ?? ""
        let name = stringOrEmpty(user, "name")
        var following: Int?
        if let raw = profile?["total_follow_users"], !(raw is NSNull) {
            if let number = raw as? NSNumber {
                following = number.intValue
            } else if let text = raw as? String {
                following = Int(text)
            }
            if let value = following, value < 0 { following = nil }
        }
        return MyProfile(
            userId: uid > 0 ? uid : fallbackUserId,
            name: name.isEmpty ? fallbackName : name,
            avatarUrl: medium.isEmpty ? square : medium,
            comment: stringOrEmpty(user, "comment"),
            totalIllusts: profile.map { intOrZero($0, "total_illusts") } ?? 0,
            followingCount: following
        )
    }

    /// 网页用户信息 `ajax/user/{id}?full=1` 的 `body.image`（画师头像）。
    public static func parseUserAvatar(_ body: String) -> String {
        guard let root = parseObject(body),
              let b = root["body"] as? [String: Any] else { return "" }
        return stringOrEmpty(b, "image")
    }

    /// 画师全部作品 id：`ajax/user/{id}/profile/all` 的 `body.illusts` 键；
    /// 排除当前作品，按 id 倒序取前 limit 个。
    public static func parseUserWorkIds(_ body: String, excludeId: Int64 = 0, limit: Int = 12) -> [Int64] {
        guard let root = parseObject(body),
              let b = root["body"] as? [String: Any],
              let illusts = b["illusts"] as? [String: Any] else { return [] }
        return illusts.keys
            .compactMap { Int64($0) }
            .filter { $0 > 0 && $0 != excludeId }
            .sorted(by: >)
            .prefix(max(limit, 0))
            .map { $0 }
    }

    /// 画师作品列表：`ajax/user/{id}/profile/illusts` 的 `body.works`（按 id 倒序取前 limit 个）。
    public static func parseUserWorks(_ body: String, limit: Int = 12) -> [Illust] {
        guard let root = parseObject(body),
              let b = root["body"] as? [String: Any],
              let works = b["works"] as? [String: Any] else { return [] }
        let items: [Illust] = works.compactMap { key, value in
            guard let w = value as? [String: Any] else { return nil }
            let url = stringOrEmpty(w, "url")
            guard !url.isEmpty else { return nil }
            let id = Int64(stringOrEmpty(w, "id")) ?? Int64(key) ?? 0
            guard id > 0 else { return nil }
            return Illust(
                rank: 1,
                id: id,
                title: stringOrEmpty(w, "title"),
                userName: stringOrEmpty(w, "userName"),
                userId: longOrZero(w, "userId"),
                tags: workTagNames(w),
                width: 0,
                height: 0,
                viewCount: 0,
                thumbUrl: url.replacingOccurrences(of: "/c/250x250_80_a2/", with: "/c/540x540_70/"),
                type: intOrZero(w, "illustType"),
                pageCount: max(flexIntOr(w, "pageCount", 1), 1),
                xRestrict: intOrZero(w, "xRestrict"),
                aiType: intOrZero(w, "aiType")
            )
        }
        return Array(items.sorted { $0.id > $1.id }.prefix(max(limit, 0)))
    }

    /// 标签数组兼容字符串与 `{name}` / `{tag}` 对象两种写法。
    private static func workTagNames(_ obj: [String: Any]) -> [String] {
        guard let arr = obj["tags"] as? [Any] else { return [] }
        return arr.compactMap { item in
            let name: String
            if let tagObj = item as? [String: Any] {
                let byName = stringOrEmpty(tagObj, "name")
                name = byName.isEmpty ? stringOrEmpty(tagObj, "tag") : byName
            } else if let s = item as? String {
                name = s
            } else {
                return nil
            }
            return name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : name
        }
    }

    // ── JSON 兼容工具（口径对齐 Gson） ───────────────────────────────────

    static func parseObject(_ body: String) -> [String: Any]? {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = body.data(using: .utf8) else { return nil }
        guard let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return nil
        }
        return obj as? [String: Any]
    }

    /// 数字字段可能是 `3`，也可能是 `"3"`（网页接口常见），两种都认。
    static func flexIntOr(_ obj: [String: Any], _ key: String, _ fallback: Int) -> Int {
        guard let value = obj[key], !(value is NSNull) else { return fallback }
        if let num = value as? NSNumber { return num.intValue }
        if let s = value as? String { return Int(s) ?? fallback }
        return fallback
    }

    static func intOrZero(_ obj: [String: Any], _ key: String) -> Int {
        guard let value = obj[key], !(value is NSNull) else { return 0 }
        if let num = value as? NSNumber { return num.intValue }
        if let s = value as? String { return Int(s) ?? 0 }
        return 0
    }

    static func longOrZero(_ obj: [String: Any], _ key: String) -> Int64 {
        guard let value = obj[key], !(value is NSNull) else { return 0 }
        if let num = value as? NSNumber { return num.int64Value }
        if let s = value as? String { return Int64(s) ?? 0 }
        return 0
    }

    static func stringOrEmpty(_ obj: [String: Any], _ key: String) -> String {
        guard let value = obj[key], !(value is NSNull) else { return "" }
        return stringValue(value)
    }

    static func stringValue(_ value: Any) -> String {
        if let s = value as? String { return s }
        if let num = value as? NSNumber { return num.stringValue }
        return ""
    }

    static func stringArray(_ raw: Any?) -> [String]? {
        guard let arr = raw as? [Any] else { return nil }
        return arr.compactMap { el in
            guard !(el is NSNull) else { return nil }
            if let s = el as? String { return s }
            if let n = el as? NSNumber { return n.stringValue }
            return nil
        }
    }
}
