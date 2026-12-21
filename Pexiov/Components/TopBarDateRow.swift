import SwiftUI
import PexiovCore

/// 东京时区的日期口径：日榜数据滞后约两天，可选上限 = 今天(东京) - 2。
enum TokyoDate {
    static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? TimeZone(secondsFromGMT: 9 * 3600)!
        cal.firstWeekday = 2
        return cal
    }

    static var today: Date {
        calendar.startOfDay(for: Date())
    }

    static var latest: Date {
        calendar.date(byAdding: .day, value: -2, to: today) ?? today
    }

    /// YYYYMMDD → Date（东京零点）。
    static func date(fromCompact value: String?) -> Date? {
        guard let value, value.count == 8,
              let y = Int(value.prefix(4)),
              let m = Int(value.dropFirst(4).prefix(2)),
              let d = Int(value.dropFirst(6).prefix(2)) else { return nil }
        var comps = DateComponents()
        comps.year = y
        comps.month = m
        comps.day = d
        return calendar.date(from: comps)
    }

    static func compact(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func monthDayLabel(_ date: Date) -> String {
        let c = calendar.dateComponents([.month, .day], from: date)
        return I18n.f("{0}月{1}日", String(describing: c.month ?? 1), String(describing: c.day ?? 1))
    }

    static func startOfMonth(_ date: Date) -> Date {
        let c = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: c) ?? date
    }
}

/// 顶栏日期切换行：‹ 日期 ›，点日期弹出日历（单日模式）选任意一天。
@MainActor
struct TopBarDateRow: View {
    let date: String?
    let onSelectDate: (String?) -> Void
    var onSheetVisibilityChange: (Bool) -> Void = { _ in }

    @Environment(\.pexiovColors) private var colors
    @State private var showCalendar = false

    private var cal: Calendar { TokyoDate.calendar }
    private var latest: Date { TokyoDate.latest }
    private var current: Date { TokyoDate.date(fromCompact: date) ?? latest }
    private var label: String { date == nil ? I18n.t("最新一期") : TokyoDate.monthDayLabel(current) }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                let prev = cal.date(byAdding: .day, value: -1, to: current) ?? current
                Haptics.shared.impact(.light)
                onSelectDate(TokyoDate.compact(prev))
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(I18n.t("前一天"))

            Button {
                showCalendar = true
            } label: {
                Text(label)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                let next = cal.date(byAdding: .day, value: 1, to: current) ?? current
                if next <= latest {
                    Haptics.shared.impact(.light)
                    onSelectDate(next == latest ? nil : TokyoDate.compact(next))
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(colors.onSurfaceVariant.opacity(date != nil ? 1 : 0.35))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(date == nil)
            .accessibilityLabel(I18n.t("后一天"))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2)
        .onChange(of: showCalendar) { _, open in
            onSheetVisibilityChange(open)
        }
        .onDisappear {
            if showCalendar {
                showCalendar = false
                onSheetVisibilityChange(false)
            }
        }
        .sheet(isPresented: $showCalendar) {
            CalendarSheet(
                current: current,
                latest: latest,
                onPick: { picked in
                    onSelectDate(picked == latest ? nil : TokyoDate.compact(picked))
                    showCalendar = false
                },
                onLatest: {
                    onSelectDate(nil)
                    showCalendar = false
                }
            )
        }
    }
}

/// 日历弹层：单日选择，上限为最新一期，底部「回到最新一期」。
@MainActor
struct CalendarSheet: View {
    let current: Date
    let latest: Date
    let onPick: (Date) -> Void
    let onLatest: () -> Void

    @Environment(\.pexiovColors) private var colors
    @State private var displayMonth: Date?

    private let cal = TokyoDate.calendar

    var body: some View {
        let monthDate = displayMonth ?? TokyoDate.startOfMonth(current)
        let monthComps = cal.dateComponents([.year, .month], from: monthDate)
        let year = monthComps.year ?? 0
        let month = monthComps.month ?? 1
        let days = cal.range(of: .day, in: .month, for: monthDate)?.count ?? 30
        let leading = leadingBlanks(for: monthDate)
        let latestMonth = TokyoDate.startOfMonth(latest)
        let minMonth = cal.date(from: DateComponents(year: 2007, month: 1, day: 1)) ?? monthDate

        VStack(spacing: 0) {
            HStack {
                Button {
                    if let prev = cal.date(byAdding: .month, value: -1, to: monthDate), prev >= minMonth {
                        displayMonth = prev
                        Haptics.shared.impact(.light)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                Text(String(format: "%04d-%02d", year, month))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(colors.onSurface)

                Spacer()

                Button {
                    if let next = cal.date(byAdding: .month, value: 1, to: monthDate), next <= latestMonth {
                        displayMonth = next
                        Haptics.shared.impact(.light)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)

            HStack(spacing: 0) {
                ForEach(["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"], id: \.self) { day in
                    Text(day)
                        .font(.system(size: 12))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 10)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 6) {
                ForEach(0..<(leading + days), id: \.self) { idx in
                    if idx < leading {
                        Color.clear.frame(height: 40)
                    } else {
                        let day = idx - leading + 1
                        if let date = cal.date(byAdding: .day, value: day - 1, to: monthDate) {
                            let selected = cal.isDate(date, inSameDayAs: current)
                            let disabled = date > latest
                            Button {
                                Haptics.shared.select()
                                onPick(date > latest ? latest : date)
                            } label: {
                                Text("\(day)")
                                    .font(.system(size: 16, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(
                                        disabled
                                            ? colors.onSurfaceVariant.opacity(0.35)
                                            : (selected ? colors.onPrimary : colors.onSurface)
                                    )
                                    .frame(width: 40, height: 40)
                                    .background {
                                        if selected {
                                            Circle().fill(colors.primary)
                                        }
                                    }
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .disabled(disabled)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            Spacer(minLength: 0)

            FlatTextButton(text: I18n.t("回到最新一期"), fullWidth: true) {
                onLatest()
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 44)
        }
        .presentationDetents([.fraction(0.5)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground(.ultraThinMaterial)
    }

    private func leadingBlanks(for monthDate: Date) -> Int {
        let weekday = cal.component(.weekday, from: monthDate) // 1 = Sun ... 7 = Sat
        return (weekday + 5) % 7 // Monday first
    }
}
