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
    public static var HINT: String { L10n.errorCanTConnectCheckYour }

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
        if let pe = error as? PixivError, case .message(let text) = pe, !text.isEmpty {
            return text
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotFindHost, .dnsLookupFailed:
                return L10n.errorCouldnTResolveThePixiv
            case .cannotConnectToHost:
                return L10n.errorCanTConnectIsYour
            case .timedOut:
                return L10n.errorConnectionTimedOutTryAnother
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
                 .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot,
                 .clientCertificateRejected, .clientCertificateRequired:
                return L10n.errorHandshakeFailedTryAnotherProxy
            default:
                return L10n.errorNetworkErrorCheckYourProxy
            }
        }
        if error is PixivError {
            return L10n.errorSomethingWentWrongTryAgain
        }
        return L10n.errorSomethingWentWrongTryAgain
    }

    /// 只有文案、没有异常时用。
    public static func of(message: String?) -> String { HINT }

    private static func text(forHTTP code: Int) -> String {
        switch code {
        case 401, 403:
            return L10n.errorPixivBlockedTheRequestHttp(String(code))
        case 404:
            return L10n.errorPageNotFoundHttp404
        case 429:
            return L10n.errorTooManyRequestsHttp429
        case 500...599:
            return L10n.errorPixivSneezedHttpTryAgain(String(code))
        default:
            return L10n.errorThatDidnTWorkHttp(String(code))
        }
    }
}
