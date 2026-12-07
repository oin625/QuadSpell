import Foundation

/// State Council holiday notices for mainland China. Explicit exceptions take priority over weekdays.
enum ChinaWorkdayCalendar {
    private struct Year {
        let holidays: [ClosedRange<Int>]
        let makeupDays: Set<Int>
    }

    // Dates are written as month × 100 + day. Split holiday spans at month boundaries.
    private static let years: [Int: Year] = [
        // https://www.gov.cn/zhengce/content/202411/content_6986382.htm
        2025: Year(holidays: [101...101, 128...131, 201...204, 404...406, 501...505,
                              531...531, 601...602, 1001...1008],
                   makeupDays: [126, 208, 427, 928, 1011]),
        // https://www.gov.cn/zhengce/content/202511/content_7047090.htm
        2026: Year(holidays: [101...103, 215...223, 404...406, 501...505, 619...621,
                              925...927, 1001...1007],
                   makeupDays: [104, 214, 228, 509, 920, 1010]),
        // https://www.gov.cn/zhengce/content/202611/content_7085101.htm
        2027: Year(holidays: [101...103, 205...213, 403...405, 501...505, 609...609,
                              915...915, 1001...1007],
                   makeupDays: [131, 214, 508, 926, 1009]),
    ]

    static func covers(_ date: Date, calendar: Calendar) -> Bool {
        years[calendar.component(.year, from: date)] != nil
    }

    static func isWorkday(_ date: Date, calendar: Calendar) -> Bool {
        let components = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        guard let year = components.year.flatMap({ years[$0] }), let month = components.month,
              let day = components.day, let weekday = components.weekday else { return false }
        let monthDay = month * 100 + day
        if year.makeupDays.contains(monthDay) { return true }
        if year.holidays.contains(where: { $0.contains(monthDay) }) { return false }
        return (2...6).contains(weekday)
    }
}
