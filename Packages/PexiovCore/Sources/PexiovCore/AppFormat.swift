import Foundation

/// 统一日期与紧凑数字格式化：始终绑定 `ResolvedLanguage.locale`，避免绕过 App 内语言设置。
public enum AppFormat {

    /// 短日期 + 短时间（如账号到期时间、动态发布时间、日志修改时间）。
    public static func dateTime(
        _ date: Date,
        language: ResolvedLanguage = LanguageSettings.shared.safeResolved
    ) -> String {
        date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened)
                .locale(language.locale)
        )
    }

    /// 月日标签（如排行顶栏日期，支持指定时区如 `Asia/Tokyo`）。
    public static func monthDay(
        _ date: Date,
        timeZone: TimeZone = .current,
        language: ResolvedLanguage = LanguageSettings.shared.safeResolved
    ) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .omitted)
            .month(.abbreviated)
            .day()
            .locale(language.locale)
        style.timeZone = timeZone
        return date.formatted(style)
    }

    /// 紧凑数字（如 `1.2K` / `1.2万` / `1.2萬`），走 Foundation `FormatStyle` 并绑定当前语言 Locale。
    public static func compactCount(
        _ value: Int,
        language: ResolvedLanguage = LanguageSettings.shared.safeResolved
    ) -> String {
        guard abs(value) >= 1000 else { return String(value) }
        return value.formatted(
            .number
                .notation(.compactName)
                .precision(.fractionLength(0...1))
                .locale(language.locale)
        )
    }
}
