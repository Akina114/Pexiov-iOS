import Foundation

/// 由 `img-master` 的 1200px 图反推**原图**地址。
///
/// pixiv 的原图在 `img-original/img/年/月/日/时/分/秒/{id}_p{页}.{扩展名}`，
/// 扩展名取决于上传时格式（png / jpg / gif 都有），所以按顺序给出候选、逐个试。
public enum PixivOriginal {

    private static let masterRegex = try! NSRegularExpression(
        pattern: #"/img-master/img/(\d{4}/\d{2}/\d{2}/\d{2}/\d{2}/\d{2})/(\d+)_p(\d+)_[^/]+\.(\w+)$"#
    )

    /// 按 jpg → png → gif 的顺序返回候选原图地址（jpg 最常见，先试它省一次 404）；解析不出来时退回原 URL。
    public static func candidates(_ masterUrl: String, index: Int = 0) -> [String] {
        if masterUrl.isEmpty { return [] }
        let ns = masterUrl as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        guard let match = masterRegex.firstMatch(in: masterUrl, range: fullRange) else {
            return [masterUrl]
        }
        let path = ns.substring(with: match.range(at: 1))
        let id = ns.substring(with: match.range(at: 2))
        let matchedPage = Int(ns.substring(with: match.range(at: 3))) ?? 0
        let page = index >= 0 ? index : matchedPage
        return ["jpg", "png", "gif"].map { ext in
            "https://i.pximg.net/img-original/img/\(path)/\(id)_p\(page).\(ext)"
        }
    }

    /// 候选里最后一个的扩展名（用于失败兜底命名）。
    public static func guessedExtension(_ url: String) -> String {
        guard let dot = url.lastIndex(of: ".") else { return "jpg" }
        let ext = String(url[url.index(after: dot)...])
        return ext.isEmpty ? "jpg" : ext.lowercased()
    }
}
