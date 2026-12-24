import Foundation
import os

/// 关键路径的结构化日志（按模块分类）。禁止输出令牌、API Key、Cookie 原文或用户邮箱。
enum AppLog {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.nexio.pixiv.ios"

    static let auth = Logger(subsystem: subsystem, category: "auth")
    static let network = Logger(subsystem: subsystem, category: "network")
    static let cache = Logger(subsystem: subsystem, category: "cache")
    static let storage = Logger(subsystem: subsystem, category: "storage")
    static let background = Logger(subsystem: subsystem, category: "background")
    static let download = Logger(subsystem: subsystem, category: "download")
}
