import Foundation

/// pixivision（pixiv 官方特辑站）的一篇文章。
public struct PixivisionItem: Codable, Hashable, Sendable, Identifiable {
    public var id: Int64
    public var title: String
    public var category: String
    public var coverUrl: String
    /// 站内地址，如 `https://www.pixivision.net/zh/a/12286`。
    public var url: String

    public init(id: Int64, title: String, category: String, coverUrl: String, url: String) {
        self.id = id
        self.title = title
        self.category = category
        self.coverUrl = coverUrl
        self.url = url
    }
}

/// 漫画相关标签识别：特辑的「本文标签」或分类里出现这些词，就按漫画特辑对待。
public enum MangaTags {
    private static let keywords = [
        "漫画", "漫畫", "四格", "条漫", "條漫", "连环画", "連環畫",
        "マンガ", "コミック", "劇画", "4コマ", "４コマ", "四コマ",
        "manga", "comic", "webtoon", "yonkoma", "4-koma", "4koma",
    ]

    public static func isManga(_ tag: String) -> Bool {
        let normalized = tag.lowercased()
        return keywords.contains { normalized.contains($0) }
    }

    public static func anyManga(_ tags: [String]) -> Bool {
        tags.contains(where: isManga)
    }
}

/// pixiv 站内链接 → 应用内页面（对应原版 `data/PixivLink.kt`）。
public enum PixivLink: Equatable, Sendable {
    case artwork(Int64)
    case user(Int64)
    case tag(String)
    case pixivision(Int64)
    case me(String)
    case unknown

    private static let localePrefix = try! NSRegularExpression(pattern: "^[a-z]{2}(-[a-z]{2,4})?$")

    public static func parse(_ raw: String?) -> PixivLink {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let components = URLComponents(string: raw) else { return .unknown }
        let scheme = (components.scheme ?? "").lowercased()
        guard scheme == "https" || scheme == "http" else { return .unknown }
        let host = (components.host ?? "").lowercased()
        let rawSegments = components.path.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        // `/en/artworks/123` 这类语言前缀剥一层
        var path = rawSegments
        while let first = path.first,
              localePrefix.firstMatch(in: first, range: NSRange(location: 0, length: (first as NSString).length)) != nil {
            path.removeFirst()
        }
        if path.isEmpty { path = rawSegments }
        if host.hasSuffix("pixivision.net") {
            guard path.first?.lowercased() == "a", path.count > 1, let id = Int64(path[1]), id > 0 else { return .unknown }
            return .pixivision(id)
        }
        if host.hasSuffix("pixiv.me") {
            guard let name = path.first, !name.isEmpty else { return .unknown }
            return .me(name)
        }
        guard host == "pixiv.net" || host.hasSuffix(".pixiv.net") else { return .unknown }
        let head = path.first?.lowercased() ?? ""
        switch head {
        case "artworks", "i":
            guard path.count > 1, let id = Int64(path[1]), id > 0 else { return .unknown }
            return .artwork(id)
        case "users":
            guard path.count > 1, let id = Int64(path[1]), id > 0 else { return .unknown }
            return .user(id)
        case "member.php":
            guard let idText = components.queryItems?.first(where: { $0.name == "id" })?.value,
                  let id = Int64(idText), id > 0 else { return .unknown }
            return .user(id)
        case "tags":
            guard path.count > 1, let name = path[1].removingPercentEncoding, !name.isEmpty else { return .unknown }
            return .tag(name)
        default:
            return .unknown
        }
    }
}

/// pixivision 首页 HTML 解析：抓服务端渲染的 `_article-card`。
public enum PixivisionParsers {
    private static let cardRegex = try! NSRegularExpression(pattern: "<article class=\"_article-card[^>]*>(.*?)</article>", options: [.dotMatchesLineSeparators])
    private static let idRegex = try! NSRegularExpression(pattern: "/a/(\\d+)")
    private static let coverRegex = try! NSRegularExpression(pattern: "background-image:\\s*url\\(([^)]*)\\)")
    private static let categoryRegex = try! NSRegularExpression(pattern: "_category-label[^>]*>([^<]+)<")
    private static let titleRegex = try! NSRegularExpression(pattern: "arc__title[^>]*>\\s*<a[^>]*>(.*?)</a>", options: [.dotMatchesLineSeparators])

    public static func parseList(_ html: String, lang: String, limit: Int = 10) -> [PixivisionItem] {
        let ns = html as NSString
        var result: [PixivisionItem] = []
        for match in cardRegex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            guard match.numberOfRanges > 1 else { continue }
            let block = ns.substring(with: match.range(at: 1))
            let blockNs = block as NSString
            let fullRange = NSRange(location: 0, length: blockNs.length)
            guard let idMatch = idRegex.firstMatch(in: block, range: fullRange),
                  idMatch.numberOfRanges > 1,
                  let id = Int64(blockNs.substring(with: idMatch.range(at: 1))) else { continue }
            var cover = ""
            if let coverMatch = coverRegex.firstMatch(in: block, range: fullRange), coverMatch.numberOfRanges > 1 {
                let raw = blockNs.substring(with: coverMatch.range(at: 1))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "'\" "))
                if !raw.isEmpty {
                    cover = raw.hasPrefix("//") ? "https:" + raw : raw
                }
            }
            if cover.isEmpty {
                cover = "https://embed.pixiv.net/pixivision/\(lang)/a/\(id)/ogimage.jpg"
            }
            let title: String
            if let titleMatch = titleRegex.firstMatch(in: block, range: fullRange), titleMatch.numberOfRanges > 1 {
                title = clean(blockNs.substring(with: titleMatch.range(at: 1)))
            } else {
                title = ""
            }
            if title.isEmpty { continue }
            let category: String
            if let categoryMatch = categoryRegex.firstMatch(in: block, range: fullRange), categoryMatch.numberOfRanges > 1 {
                category = clean(blockNs.substring(with: categoryMatch.range(at: 1)))
            } else {
                category = ""
            }
            result.append(PixivisionItem(
                id: id,
                title: title,
                category: category,
                coverUrl: cover,
                url: "https://www.pixivision.net/\(lang)/a/\(id)"
            ))
            if result.count >= limit { break }
        }
        return result
    }

    static func clean(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        text = decodeEntities(text)
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func decodeEntities(_ raw: String) -> String {
        raw.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }
}

/// 特辑正文里的 pixiv 作品块（`am__work`）：标题 + 画师 + 作品图，渲染成作品卡。
public struct ArticleWork: Hashable, Sendable {
    public var artworkId: Int64
    public var title: String
    public var artistId: Int64
    public var artistName: String
    public var imageUrl: String
    public var avatarUrl: String

    public init(
        artworkId: Int64,
        title: String,
        artistId: Int64,
        artistName: String,
        imageUrl: String,
        avatarUrl: String = ""
    ) {
        self.artworkId = artworkId
        self.title = title
        self.artistId = artistId
        self.artistName = artistName
        self.imageUrl = imageUrl
        self.avatarUrl = avatarUrl
    }

    public var artworkUrl: String {
        "https://www.pixiv.net/artworks/\(artworkId)"
    }

    public var artistUrl: String {
        artistId > 0 ? "https://www.pixiv.net/users/\(artistId)" : ""
    }
}

/// 正文节点：只保留排版需要的语义，站点换样式也不影响渲染。
public enum ArticleNode: Hashable, Sendable {
    case heading(level: Int, text: String)
    case text(String)
    case quote(String)
    case bullet(String)
    case image(url: String)
    case link(text: String, url: String)
    case work(ArticleWork)
    case articleCard(PixivisionItem)
}

/// 抓下来的文章：标题 + 按顺序的节点 + 本文标签 + 底部相关特辑。
public struct ArticleContent: Hashable, Sendable {
    public var title: String
    public var url: String
    public var nodes: [ArticleNode]
    public var tags: [String]
    public var related: [PixivisionItem]

    public init(
        title: String,
        url: String,
        nodes: [ArticleNode],
        tags: [String] = [],
        related: [PixivisionItem] = []
    ) {
        self.title = title
        self.url = url
        self.nodes = nodes
        self.tags = tags
        self.related = related
    }
}

/// 通用 HTML → 原生节点解析（对应原版 `ArticleHtml.kt`）。
public enum ArticleHtmlParser {
    private static let tagRegex = try! NSRegularExpression(pattern: "<[^>]+>")
    private static let imgSrcRegex = try! NSRegularExpression(pattern: "src=\"([^\"]+)\"")
    private static let hrefRegex = try! NSRegularExpression(pattern: "href=\"([^\"]+)\"")
    private static let titleRegex = try! NSRegularExpression(pattern: "<title[^>]*>(.*?)</title>", options: [.dotMatchesLineSeparators, .caseInsensitive])
    private static let h1Regex = try! NSRegularExpression(pattern: "<h1[^>]*>(.*?)</h1>", options: [.dotMatchesLineSeparators, .caseInsensitive])
    private static let bgImageRegex = try! NSRegularExpression(pattern: "background-image:\\s*url\\(([^)]*)\\)")
    private static let classRegex = try! NSRegularExpression(pattern: "class=\"([^\"]*)\"")
    private static let tagAnchorRegex = try! NSRegularExpression(pattern: "<a[^>]*href=\"([^\"]+)\"[^>]*>(.*?)</a>", options: [.dotMatchesLineSeparators])
    private static let scriptRegex = try! NSRegularExpression(pattern: "<script[\\s\\S]*?</script>", options: [.caseInsensitive])
    private static let styleRegex = try! NSRegularExpression(pattern: "<style[\\s\\S]*?</style>", options: [.caseInsensitive])
    private static let articleItemRegex = try! NSRegularExpression(
        pattern: "<div[^>]*class=\"[^\"]*article-item _feature-article-body__([a-z_]+)[^\"]*\"[^>]*>",
        options: [.caseInsensitive]
    )
    private static let imgTagRegex = try! NSRegularExpression(pattern: "<img[^>]+>", options: [.caseInsensitive])
    private static let workTitleRegex = try! NSRegularExpression(
        pattern: "<h3[^>]*class=\"[^\"]*am__work__title[^\"]*\"[^>]*>.*?<a[^>]*>(.*?)</a>",
        options: [.dotMatchesLineSeparators, .caseInsensitive]
    )
    private static let workArtistRegex = try! NSRegularExpression(
        pattern: "<p[^>]*class=\"[^\"]*am__work__user-name[^\"]*\"[^>]*>.*?<a[^>]*>(.*?)</a>",
        options: [.dotMatchesLineSeparators, .caseInsensitive]
    )
    private static let artworkIdRegex = try! NSRegularExpression(pattern: "/artworks/(\\d+)")
    private static let userIdRegex = try! NSRegularExpression(pattern: "/users/(\\d+)")
    private static let articleIdRegex = try! NSRegularExpression(pattern: "/a/(\\d+)")
    private static let relatedCardRegex = try! NSRegularExpression(
        pattern: "<article class=\"_article-related-card-test\">(.*?)</article>",
        options: [.dotMatchesLineSeparators, .caseInsensitive]
    )
    private static let relatedTitleRegex = try! NSRegularExpression(
        pattern: "<h4[^>]*class=\"[^\"]*arrct__title[^\"]*\"[^>]*>.*?<a[^>]*>(.*?)</a>",
        options: [.dotMatchesLineSeparators, .caseInsensitive]
    )
    private static let relatedHrefRegex = try! NSRegularExpression(pattern: "href=\"([^\"]+)\"")
    private static let articleCardTitleRegex = try! NSRegularExpression(
        pattern: "<h[1-3][^>]*class=\"[^\"]*arc__title[^\"]*\"[^>]*>.*?<a[^>]*>(.*?)</a>",
        options: [.dotMatchesLineSeparators, .caseInsensitive]
    )
    private static let articleCardCategoryRegex = try! NSRegularExpression(
        pattern: "_category-label[^>]*>([^<]+)<",
        options: [.caseInsensitive]
    )

    private static let decorativeMarks = ["mark", "logo", "icon", "effect", "placeholder", "loading", "avatar"]
    private static let blockTags: Set<String> = [
        "p", "div", "section", "article", "li", "ul", "ol", "blockquote",
        "h1", "h2", "h3", "h4", "h5", "h6", "td", "tr", "table", "dl", "dd", "dt",
    ]

    public static func parseArticle(html: String, url: String) -> ArticleContent {
        let title: String
        if let match = h1Regex.firstMatch(in: html, range: NSRange(location: 0, length: (html as NSString).length)) ?? titleRegex.firstMatch(in: html, range: NSRange(location: 0, length: (html as NSString).length)),
           match.numberOfRanges > 1 {
            title = cleanText((html as NSString).substring(with: match.range(at: 1)))
        } else {
            title = ""
        }
        return ArticleContent(
            title: title,
            url: url,
            nodes: parse(html: html, baseUrl: url),
            tags: parseTags(html),
            related: parseRelated(html, baseUrl: url)
        )
    }

    public static func parseTags(_ html: String) -> [String] {
        let ns = html as NSString
        var markers: [Int] = []
        for pattern in ["am__tags", "_tag-list"] {
            for match in regex(pattern).matches(in: html, range: NSRange(location: 0, length: ns.length)) {
                markers.append(match.range.location)
            }
        }
        for start in markers {
            guard start >= 0, start <= ns.length else { continue }
            let searchRange = NSRange(location: start, length: ns.length - start)
            guard let ulRange = html.range(of: "</ul>", options: [], range: Range(searchRange, in: html)),
                  let startIndex = Range(NSRange(location: start, length: 0), in: html)?.lowerBound else {
                continue
            }
            let region = String(html[startIndex..<ulRange.lowerBound])
            let regionNs = region as NSString
            var tags: [String] = []
            for match in tagAnchorRegex.matches(in: region, range: NSRange(location: 0, length: regionNs.length)) {
                guard match.numberOfRanges > 2 else { continue }
                let href = regionNs.substring(with: match.range(at: 1))
                if !href.contains("/t/") && !href.contains("/tags/") { continue }
                let raw = regionNs.substring(with: match.range(at: 2))
                    .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                let tag = cleanText(raw)
                if !tag.isEmpty, tag.utf16.count <= 40, !tags.contains(tag) {
                    tags.append(tag)
                    if tags.count >= 12 { break }
                }
            }
            if !tags.isEmpty { return tags }
        }
        return []
    }

    public static func parse(html: String, baseUrl: String) -> [ArticleNode] {
        let body = stripScriptsAndStyles(articleRegion(html))
        let ns = body as NSString
        let items = articleItemRegex.matches(in: body, range: NSRange(location: 0, length: ns.length))
        var out: [ArticleNode] = []
        var cursor = 0
        for (offset, item) in items.enumerated() {
            let start = item.range.location
            if start > cursor {
                let fragment = ns.substring(with: NSRange(location: cursor, length: start - cursor))
                out.append(contentsOf: parseFragment(fragment, baseUrl: baseUrl))
            }
            let end = offset + 1 < items.count ? items[offset + 1].range.location : ns.length
            let block = ns.substring(with: NSRange(location: start, length: end - start))
            let kind = ns.substring(with: item.range(at: 1)).lowercased()
            switch kind {
            case "article_thumbnail":
                // 封面已在页面顶部展示，正文里的 eyecatch 不再重复渲染。
                break
            case "pixiv_illust":
                if let work = parseWork(block, baseUrl: baseUrl) {
                    out.append(.work(work))
                } else {
                    out.append(contentsOf: parseFragment(block, baseUrl: baseUrl))
                }
            case "article_card":
                if let card = parseArticleCard(block, baseUrl: baseUrl) {
                    out.append(.articleCard(card))
                } else {
                    out.append(contentsOf: parseFragment(block, baseUrl: baseUrl))
                }
            default:
                out.append(contentsOf: parseFragment(block, baseUrl: baseUrl))
            }
            cursor = end
        }
        if cursor < ns.length {
            let tail = ns.substring(with: NSRange(location: cursor, length: ns.length - cursor))
            out.append(contentsOf: parseFragment(tail, baseUrl: baseUrl))
        }
        var distinct: [ArticleNode] = []
        for node in out where distinct.last != node {
            distinct.append(node)
        }
        return stripSignupPromo(distinct)
    }

    /// 去掉 Pixivision 正文末尾自带的 pixiv 注册推广块（标题 + logo 图 + 文案 + 注册链接）。
    private static func stripSignupPromo(_ nodes: [ArticleNode]) -> [ArticleNode] {
        var result = nodes
        var index = result.count - 1
        while index >= 0 {
            guard case .link(_, let url) = result[index], url.contains("accounts.pixiv.net/signup") else {
                index -= 1
                continue
            }
            var start = index
            let lower = max(0, index - 6)
            if index > lower {
                for candidate in stride(from: index - 1, through: lower, by: -1) {
                    if case .heading(_, let text) = result[candidate], text.lowercased().contains("pixiv") {
                        start = candidate
                        break
                    }
                }
            }
            if start == index {
                var cursor = index
                backward: while cursor > 0 {
                    switch result[cursor - 1] {
                    case .image(let imageUrl) where imageUrl.contains("798978602.png"):
                        cursor -= 1
                    case .text(let text) where text.lowercased().contains("pixiv")
                        || text.contains("注册")
                        || text.contains("註冊")
                        || text.contains("登録")
                        || text.lowercased().contains("sign up")
                        || text.lowercased().contains("register"):
                        cursor -= 1
                    default:
                        break backward
                    }
                }
                start = cursor
            }
            result.removeSubrange(start...index)
            index = start - 1
        }
        return result
    }

    private static func stripScriptsAndStyles(_ html: String) -> String {
        var body = html
        let mutable = NSMutableString(string: body)
        for regex in [scriptRegex, styleRegex] {
            let matches = regex.matches(in: body, range: NSRange(location: 0, length: (body as NSString).length))
            for match in matches.reversed() {
                mutable.replaceCharacters(in: match.range, with: " ")
            }
            body = mutable as String
        }
        return body
    }

    private static func parseFragment(_ body: String, baseUrl: String) -> [ArticleNode] {
        let ns = body as NSString
        var out: [ArticleNode] = []
        let buffer = NSMutableString()
        var anchorHref: String?
        var anchorTextStart = -1
        var skipDepth = 0
        var index = 0

        for match in tagRegex.matches(in: body, range: NSRange(location: 0, length: ns.length)) {
            if match.range.location > index {
                buffer.append(ns.substring(with: NSRange(location: index, length: match.range.location - index)))
            }
            index = match.range.location + match.range.length
            let raw = ns.substring(with: match.range)
            let stripped = raw.hasPrefix("</") ? String(raw.dropFirst(2)) : String(raw.dropFirst())
            let tag = stripped.split(whereSeparator: { $0 == " " || $0 == ">" || $0 == "\t" || $0 == "\n" }).first.map(String.init)?.lowercased() ?? ""
            let closing = raw.hasPrefix("</")

            if tag == "script" || tag == "style" {
                if !closing { skipDepth += 1 } else if skipDepth > 0 { skipDepth -= 1 }
                continue
            }
            if skipDepth > 0 { continue }
            if tag == "img" {
                if let src = firstCapture(imgSrcRegex, in: raw).map({ absolute($0, base: baseUrl) }), isContentImage(raw, src: src) {
                    flushText(buffer, into: &out)
                    out.append(.image(url: src))
                }
                continue
            }
            if raw.contains("background-image") {
                if let captured = firstCapture(bgImageRegex, in: raw)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "'\"")),
                   !captured.isEmpty, !captured.hasSuffix(".svg") {
                    flushText(buffer, into: &out)
                    out.append(.image(url: absolute(captured, base: baseUrl)))
                }
                continue
            }
            if tag == "a" {
                if !closing {
                    anchorHref = firstCapture(hrefRegex, in: raw).map { absolute($0, base: baseUrl) }
                    anchorTextStart = buffer.length
                } else {
                    if let href = anchorHref, anchorTextStart >= 0, anchorTextStart <= buffer.length {
                        let text = cleanText(buffer.substring(with: NSRange(location: anchorTextStart, length: buffer.length - anchorTextStart)))
                        if !text.isEmpty, !href.hasPrefix("#") {
                            buffer.deleteCharacters(in: NSRange(location: anchorTextStart, length: buffer.length - anchorTextStart))
                            flushText(buffer, into: &out)
                            out.append(.link(text: text, url: href))
                        }
                    }
                    anchorHref = nil
                    anchorTextStart = -1
                }
                continue
            }
            if tag == "br" {
                buffer.append("\n")
                continue
            }
            if blockTags.contains(tag) {
                if closing {
                    let text = cleanText(buffer as String)
                    buffer.setString("")
                    if text.isEmpty { continue }
                    switch tag {
                    case "blockquote": out.append(.quote(text))
                    case "li": out.append(.bullet(text))
                    default:
                        if tag.hasPrefix("h"), tag.count == 2, let digit = Int(String(tag.dropFirst())) {
                            out.append(.heading(level: digit, text: text))
                        } else {
                            out.append(.text(text))
                        }
                    }
                } else {
                    flushText(buffer, into: &out)
                }
            }
        }
        flushText(buffer, into: &out)
        return out
    }

    /// 解析 `am__work` 作品块；字段不全时返回 nil，由调用方回退到通用解析。
    private static func parseWork(_ block: String, baseUrl: String) -> ArticleWork? {
        guard let artworkId = firstIntCapture(artworkIdRegex, in: block), artworkId > 0,
              let titleRaw = firstCapture(workTitleRegex, in: block),
              let workImage = imageSrc(in: block, className: "am__work__illust"),
              !workImage.isEmpty else {
            return nil
        }
        let title = PixivisionParsers.clean(titleRaw)
        guard !title.isEmpty else { return nil }
        let artistName = firstCapture(workArtistRegex, in: block).map { PixivisionParsers.clean($0) } ?? ""
        let artistId = firstIntCapture(userIdRegex, in: block) ?? 0
        let avatar = imageSrc(in: block, className: "am__work__uesr-icon") ?? ""
        return ArticleWork(
            artworkId: artworkId,
            title: title,
            artistId: artistId,
            artistName: artistName,
            imageUrl: absolute(workImage, base: baseUrl),
            avatarUrl: avatar.isEmpty ? "" : absolute(avatar, base: baseUrl)
        )
    }

    /// 解析正文内嵌的 `_article-card` 特辑卡片。
    private static func parseArticleCard(_ block: String, baseUrl: String) -> PixivisionItem? {
        guard let id = firstIntCapture(articleIdRegex, in: block), id > 0,
              let titleRaw = firstCapture(articleCardTitleRegex, in: block) else { return nil }
        let title = PixivisionParsers.clean(titleRaw)
        guard !title.isEmpty else { return nil }
        let category = firstCapture(articleCardCategoryRegex, in: block).map { PixivisionParsers.clean($0) } ?? ""
        let href = firstCapture(hrefRegex, in: block).map { absolute($0, base: baseUrl) } ?? ""
        let url = href.contains("/a/\(id)") ? href : "\(pixivisionRoot(baseUrl))/a/\(id)"
        var cover = ""
        if let raw = firstCapture(bgImageRegex, in: block)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "'\"")),
           !raw.isEmpty {
            cover = absolute(raw, base: baseUrl)
        }
        return PixivisionItem(id: id, title: title, category: category, coverUrl: cover, url: url)
    }

    /// 解析正文底部的 `_related-articles` 卡片列表；按 id 去重，最多 12 条。
    private static func parseRelated(_ html: String, baseUrl: String) -> [PixivisionItem] {
        guard let marker = html.range(of: "class=\"_related-articles\"")?.lowerBound else { return [] }
        let region = String(html[marker...])
        let ns = region as NSString
        var items: [PixivisionItem] = []
        var seen = Set<Int64>()
        for match in relatedCardRegex.matches(in: region, range: NSRange(location: 0, length: ns.length)) {
            guard match.numberOfRanges > 1 else { continue }
            let block = ns.substring(with: match.range(at: 1))
            let blockNs = block as NSString
            let full = NSRange(location: 0, length: blockNs.length)
            guard let idMatch = articleIdRegex.firstMatch(in: block, range: full),
                  idMatch.numberOfRanges > 1,
                  let id = Int64(blockNs.substring(with: idMatch.range(at: 1))),
                  seen.insert(id).inserted else { continue }
            guard let titleRaw = firstCapture(relatedTitleRegex, in: block) else { continue }
            let title = PixivisionParsers.clean(titleRaw)
            guard !title.isEmpty else { continue }
            let href = firstCapture(relatedHrefRegex, in: block).map { absolute($0, base: baseUrl) } ?? ""
            let url = href.contains("/a/\(id)") ? href : "\(pixivisionRoot(baseUrl))/a/\(id)"
            let cover = imageSrc(in: block, className: "thm__image").map { absolute($0, base: baseUrl) } ?? ""
            items.append(PixivisionItem(id: id, title: title, category: "", coverUrl: cover, url: url))
            if items.count >= 12 { break }
        }
        return items
    }

    private static func pixivisionRoot(_ baseUrl: String) -> String {
        if let range = baseUrl.range(of: "^(https?://[^/]+/[a-z]{2}(?:-[a-z]{2,4})?)", options: .regularExpression) {
            return String(baseUrl[range])
        }
        if let range = baseUrl.range(of: "^(https?://[^/]+)", options: .regularExpression) {
            return String(baseUrl[range])
        }
        return "https://www.pixivision.net/zh"
    }

    private static func imageSrc(in block: String, className: String) -> String? {
        let ns = block as NSString
        for match in imgTagRegex.matches(in: block, range: NSRange(location: 0, length: ns.length)) {
            let tag = ns.substring(with: match.range)
            let cls = firstCapture(classRegex, in: tag)?.lowercased() ?? ""
            guard cls.contains(className) else { continue }
            if let src = firstCapture(imgSrcRegex, in: tag) {
                let trimmed = src.trimmingCharacters(in: .whitespacesAndNewlines)
                // 季节特效活动会在真实作品图前叠一张透明雪花/落叶 PNG，跳过它，取真实作品图。
                if cls.contains("seasonal-effect") || trimmed.contains("/special/seasonal-effect-tag/") {
                    continue
                }
                return trimmed
            }
        }
        return nil
    }

    private static func firstIntCapture(_ regex: NSRegularExpression, in text: String) -> Int64? {
        guard let raw = firstCapture(regex, in: text) else { return nil }
        return Int64(raw)
    }

    // MARK: - 内部

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern)
    }

    private static func firstCapture(_ regex: NSRegularExpression, in text: String) -> String? {
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    private static func flushText(_ buffer: NSMutableString, into out: inout [ArticleNode]) {
        let text = cleanText(buffer as String)
        buffer.setString("")
        if !text.isEmpty { out.append(.text(text)) }
    }

    private static func isContentImage(_ rawTag: String, src: String) -> Bool {
        if src.hasSuffix(".svg") || src.hasPrefix("data:") { return false }
        if src.contains("/special/seasonal-effect-tag/") { return false }
        let cls = firstCapture(classRegex, in: rawTag)?.lowercased() ?? ""
        if decorativeMarks.contains(where: { cls.contains($0) }) { return false }
        if rawTag.contains("alt=\"&ldquo;") || rawTag.contains("alt=\"&rdquo;") { return false }
        return true
    }

    private static func articleRegion(_ html: String) -> String {
        if let markerRange = html.range(of: "_feature-article-body") {
            let before = html[..<markerRange.lowerBound]
            let start = before.range(of: "<", options: .backwards)?.lowerBound ?? html.startIndex
            let after = html[start...]
            var end = html.endIndex
            for closer in ["class=\"_related-articles\"", "</main>", "<footer", "</article>"] {
                if let range = after.range(of: closer), range.lowerBound > start, range.lowerBound < end {
                    end = range.lowerBound
                }
            }
            return String(html[start..<end])
        }
        guard let bodyRange = html.range(of: "<body", options: .caseInsensitive) else { return html }
        let after = html[bodyRange.lowerBound...]
        var end = html.endIndex
        for closer in ["class=\"_related-articles\"", "</main>", "<footer", "</article>"] {
            if let range = after.range(of: closer), range.lowerBound < end {
                end = range.lowerBound
            }
        }
        return String(html[bodyRange.lowerBound..<end])
    }

    private static func absolute(_ url: String, base: String) -> String {
        if url.hasPrefix("//") { return "https:" + url }
        if url.hasPrefix("http") { return url }
        if url.hasPrefix("/") {
            if let rootRange = base.range(of: "^(https?://[^/]+)", options: .regularExpression) {
                return String(base[rootRange]) + url
            }
            return url
        }
        if url.hasPrefix("#") { return url }
        guard let slash = base.lastIndex(of: "/") else { return url }
        return String(base[..<slash]) + "/" + url
    }

    private static func cleanText(_ raw: String) -> String {
        var text = PixivisionParsers.decodeEntities(raw)
        text = text.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
