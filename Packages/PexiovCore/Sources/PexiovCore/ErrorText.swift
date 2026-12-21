import Foundation

/// 统一的失败错误类型：`http(code)` 的文案形如 "HTTP 429"。
public enum PixivError: Error, LocalizedError, Equatable, Sendable {
    case http(Int)
    case message(String)

    public var message: String {
        switch self {
        case .http(let code): return "HTTP \(code)"
        case .message(let text): return text
        }
    }

    public var errorDescription: String? { message }
}

/// 统一的失败提示：按失败类型给不同的一句话，语气放软一点（与 Android 原版逐字一致）。
public enum ErrorText {

    /// 兼容旧文案。
    public static var HINT: String { I18n.t("连不上喵，检查下代理？") }

    private static let httpPattern = try! NSRegularExpression(pattern: #"HTTP\s*(\d{3})"#)

    private static func httpCode(_ message: String) -> Int? {
        let ns = message as NSString
        guard let match = httpPattern.firstMatch(in: message, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return Int(ns.substring(with: match.range(at: 1)))
    }

    public static func of(_ error: Error?) -> String {
        let message: String
        if let pe = error as? PixivError {
            message = pe.message
        } else {
            message = error?.localizedDescription ?? ""
        }
        if let code = httpCode(message) {
            return text(forHTTP: code)
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotFindHost, .dnsLookupFailed:
                return I18n.t("找不到 pixiv 的地址喵…代理开了吗？")
            case .cannotConnectToHost:
                return I18n.t("连不上喵，代理是不是没启动？")
            case .timedOut:
                return I18n.t("等太久啦喵…代理有点慢，换一个试试？")
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
                 .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot,
                 .clientCertificateRejected, .clientCertificateRequired:
                return I18n.t("握手失败喵，这个节点好像不太行")
            default:
                return I18n.t("网络出小差喵，检查下代理和网络")
            }
        }
        if error is PixivError {
            return I18n.t("出了点小状况喵，待会儿再试试")
        }
        return I18n.t("出了点小状况喵，待会儿再试试")
    }

    /// 只有文案、没有异常时用。
    public static func of(message: String?) -> String { HINT }

    private static func text(forHTTP code: Int) -> String {
        switch code {
        case 401, 403:
            return I18n.f("被 pixiv 拦住啦喵（HTTP {0}），换个代理节点试试？", String(code))
        case 404:
            return I18n.t("这个页面找不到喵（HTTP 404），可能被删掉了")
        case 429:
            return I18n.t("请求太快被限流了喵（HTTP 429），歇一会儿再来")
        case 500...599:
            return I18n.f("pixiv 那边打喷嚏了喵（HTTP {0}），等会儿再试", String(code))
        default:
            return I18n.f("这次没成功喵（HTTP {0}），看看代理还正常吗", String(code))
        }
    }
}
