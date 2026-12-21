import Foundation

/// 搜索时间范围 → `start_date` / `end_date`（yyyy-MM-dd）。
/// 对应 Android 原版 `data/SearchPeriod.kt`。
/// pixiv 的 app-api 与网页搜索都接受这一对参数（网页字段名为 `scd` / `ecd`），且只认最近一年内的区间；
/// 传「全部时间」时返回 nil，不往 URL 里塞日期。
public enum SearchPeriod {
    public static let all = 0
    public static let week = 1
    public static let month = 2
    public static let year = 3

    public struct Range: Equatable, Sendable {
        public let start: String
        public let end: String

        public init(start: String, end: String) {
            self.start = start
            self.end = end
        }
    }

    /// 全部时间返回 nil，其余返回起止两个 yyyy-MM-dd 字符串。
    public static func range(
        _ period: Int,
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> Range? {
        let startDate: Date
        switch period {
        case week:
            startDate = calendar.date(byAdding: .day, value: -7, to: today) ?? today
        case month:
            startDate = calendar.date(byAdding: .month, value: -1, to: today) ?? today
        case year:
            startDate = calendar.date(byAdding: .year, value: -1, to: today) ?? today
        default:
            return nil
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return Range(start: formatter.string(from: startDate), end: formatter.string(from: today))
    }
}
