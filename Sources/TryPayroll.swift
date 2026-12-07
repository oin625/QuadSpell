import Foundation

struct TryPayrollSchedule: Codable, Equatable {
    var start = 9 * 60 + 30
    var end = 20 * 60

    private enum CodingKeys: String, CodingKey { case start, end }
    private enum LegacyCodingKeys: String, CodingKey { case hasBreak }

    init() {}

    init(from decoder: Decoder) throws {
        self.init()
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
        // Earlier schedules included a lunch policy. Apply the requested workday when loading them.
        guard !legacy.contains(.hasBreak) else { return }
        let values = try decoder.container(keyedBy: CodingKeys.self)
        start = try values.decode(Int.self, forKey: .start)
        end = try values.decode(Int.self, forKey: .end)
    }

    var isValid: Bool { start >= 0 && start < end && end < 24 * 60 }

    var paidMinutes: Int { end - start }

    func paidSeconds(at seconds: TimeInterval) -> TimeInterval {
        max(0, min(seconds, TimeInterval(end * 60)) - TimeInterval(start * 60))
    }
}

struct TryPayroll: Codable, Equatable {
    static let storageKey = "try.payroll.settings"
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone(secondsFromGMT: 8 * 3_600)!
        return calendar
    }()

    var monthlySalary: Decimal = 0
    var schedule = TryPayrollSchedule()

    private static let salaryLimit: Decimal = 999_999_999.99
    static func isValidSalary(_ salary: Decimal) -> Bool { salary > 0 && salary <= salaryLimit }
    var isConfigured: Bool { Self.isValidSalary(monthlySalary) }

    init() {}

    init(stored data: Data) {
        if let saved = try? JSONDecoder().decode(Self.self, from: data), saved.schedule.isValid {
            self = saved
        } else {
            self.init()
        }
    }

    enum Phase: String {
        case beforeWork = "未到上班时间"
        case earning = "计薪中"
        case afterWork = "今日已下班"
        case dayOff = "休息日"
        case calendarUnavailable = "调休日历待更新"
    }

    struct Snapshot {
        var today: Decimal = 0
        var month: Decimal = 0
        var payPerHour: Decimal = 0
        var payPerMinute: Decimal { payPerHour / 60 }
        var todaySeconds: TimeInterval = 0
        var monthProgress = 0.0
        var workdays = 0
        var phase: Phase = .dayOff
    }

    func snapshot(at now: Date) -> Snapshot {
        let calendar = Self.calendar
        guard schedule.isValid, ChinaWorkdayCalendar.covers(now, calendar: calendar),
              let month = calendar.dateInterval(of: .month, for: now),
              let days = calendar.range(of: .day, in: .month, for: now) else {
            return Snapshot(phase: .calendarUnavailable)
        }
        let today = calendar.startOfDay(for: now)
        let secondsToday = now.timeIntervalSince(today)
        let dailySeconds = TimeInterval(schedule.paidMinutes * 60)
        var workdays = 0
        var completedWorkdays = 0
        for offset in 0..<days.count {
            guard let date = calendar.date(byAdding: .day, value: offset, to: month.start),
                  ChinaWorkdayCalendar.isWorkday(date, calendar: calendar) else { continue }
            workdays += 1
            if date < today { completedWorkdays += 1 }
        }

        let isWorkday = ChinaWorkdayCalendar.isWorkday(today, calendar: calendar)
        let todaySeconds = isWorkday ? schedule.paidSeconds(at: secondsToday) : 0
        let elapsedSeconds = TimeInterval(completedWorkdays) * dailySeconds + todaySeconds
        let availableSeconds = TimeInterval(workdays) * dailySeconds
        let pay = isConfigured ? monthlySalary : 0
        return Snapshot(today: pay * Decimal(todaySeconds) / Decimal(availableSeconds),
                        month: pay * Decimal(elapsedSeconds) / Decimal(availableSeconds),
                        payPerHour: pay * 3_600 / Decimal(availableSeconds),
                        todaySeconds: todaySeconds,
                        monthProgress: elapsedSeconds / availableSeconds,
                        workdays: workdays,
                        phase: phase(isWorkday: isWorkday, seconds: secondsToday))
    }

    private func phase(isWorkday: Bool, seconds: TimeInterval) -> Phase {
        guard isWorkday else { return .dayOff }
        if seconds < TimeInterval(schedule.start * 60) { return .beforeWork }
        if seconds >= TimeInterval(schedule.end * 60) { return .afterWork }
        return .earning
    }
}
