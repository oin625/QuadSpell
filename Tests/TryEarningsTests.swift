import XCTest
@testable import DBoard

final class TryEarningsTests: XCTestCase {
    private func hangzhou(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
        TryPayroll.calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute, second: second))!
    }

    func testPayUsesTheActualWorkdaysInTheMonthAndHonorsTheSchedule() {
        var payroll = TryPayroll()
        payroll.monthlySalary = 24_150
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 1, 9, 29, 59)).today, 0)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 1, 9, 30)).phase, .earning)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 1, 9, 30, 1)).todaySeconds, 1)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 1, 10, 30)).today, 100)
        let midday = payroll.snapshot(at: hangzhou(12, 1, 12, 30))
        XCTAssertEqual(midday.phase, .earning)
        XCTAssertEqual(midday.today, 300)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 1, 13)).today, 350)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 1, 19, 59, 59)).phase, .earning)
        let evening = payroll.snapshot(at: hangzhou(12, 1, 20))
        XCTAssertEqual(evening.phase, .afterWork)
        XCTAssertEqual(evening.todaySeconds, 37_800)
        XCTAssertEqual(evening.today, 1_050)
        XCTAssertEqual(evening.month, 1_050)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 1, 21)).today, 1_050)
        XCTAssertEqual(evening.workdays, 23)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 2, 10, 30)).month, 1_150)
    }

    func testWeekendAndMonthBoundaryInHangzhou() {
        var payroll = TryPayroll()
        payroll.monthlySalary = 23_000
        let weekend = payroll.snapshot(at: hangzhou(12, 5, 12))
        XCTAssertEqual(weekend.phase, .dayOff)
        XCTAssertEqual(weekend.today, 0)
        XCTAssertEqual(weekend.month, 4_000)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 31, 20)).month, 23_000)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 31, 20)).monthProgress, 1)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(12, 1)).month, 0)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(11, 30, 23, 59)).month, 23_000)
    }

    func testStateCouncilCalendarUsesHolidaysAndWeekendMakeupDaysForMonthlyPay() {
        var payroll = TryPayroll()
        payroll.monthlySalary = 18_000
        let holiday = payroll.snapshot(at: hangzhou(10, 5, 12))
        XCTAssertEqual(holiday.phase, .dayOff)
        XCTAssertEqual(holiday.today, 0)
        XCTAssertEqual(holiday.month, 0)
        XCTAssertEqual(holiday.workdays, 18)

        let makeupSaturday = payroll.snapshot(at: hangzhou(10, 10, 20))
        XCTAssertEqual(makeupSaturday.phase, .afterWork)
        XCTAssertEqual(makeupSaturday.todaySeconds, 37_800)
        XCTAssertEqual(makeupSaturday.month, 3_000)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(10, 11, 12)).phase, .dayOff)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(10, 30, 20)).month, 18_000)
    }

    func testAveragePayUsesMonthlyPaidHoursEvenOnHolidays() {
        var payroll = TryPayroll()
        payroll.monthlySalary = 22_680
        let holiday = payroll.snapshot(at: hangzhou(10, 5, 12))
        XCTAssertEqual(holiday.today, 0)
        XCTAssertEqual(holiday.payPerHour, 120)
        XCTAssertEqual(holiday.payPerMinute, 2)
        XCTAssertEqual(payroll.snapshot(at: hangzhou(10, 10, 12)).payPerHour, holiday.payPerHour)

        payroll.schedule.end = 16 * 60 + 30
        let shorterDay = payroll.snapshot(at: hangzhou(10, 10, 12))
        XCTAssertEqual(shorterDay.payPerHour, 180)
        XCTAssertEqual(shorterDay.payPerMinute, 3)
    }

    func testAnnualCalendarUsesShanghaiDatesAndNeverGuessesUnlistedYears() {
        let calendar = TryPayroll.calendar
        func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day))!
        }
        XCTAssertFalse(ChinaWorkdayCalendar.isWorkday(day(2025, 2, 4), calendar: calendar))
        XCTAssertTrue(ChinaWorkdayCalendar.isWorkday(day(2025, 2, 8), calendar: calendar))
        XCTAssertFalse(ChinaWorkdayCalendar.isWorkday(day(2027, 1, 1), calendar: calendar))
        XCTAssertTrue(ChinaWorkdayCalendar.isWorkday(day(2027, 1, 31), calendar: calendar))
        XCTAssertFalse(ChinaWorkdayCalendar.isWorkday(day(2027, 6, 9), calendar: calendar))
        XCTAssertEqual(TryPayroll().snapshot(at: day(2028, 1, 3)).phase, .calendarUnavailable)
    }

    func testCashStackUsesFractionalPayrollAmountsWithoutRoundingUp() throws {
        var payroll = TryPayroll()
        payroll.monthlySalary = 22_000
        let snapshot = payroll.snapshot(at: hangzhou(12, 1, 15, 30))
        let fromPayroll = TryCashBreakdown(amount: snapshot.today).visiblePieces.map(\.denomination)
        XCTAssertTrue(fromPayroll.contains(.hundred))

        let amount = try XCTUnwrap(Decimal(string: "590.729923123279312396812123123579789"))
        let breakdown = TryCashBreakdown(amount: amount)
        let denominations = breakdown.visiblePieces.map(\.denomination)
        XCTAssertEqual(denominations, [.oneJiao, .oneJiao, .fiveJiao, .twenty, .twenty, .fifty,
                                      .hundred, .hundred, .hundred, .hundred])
        XCTAssertEqual(breakdown.entries.first?.count, 5)
        XCTAssertEqual(breakdown.entries.reduce(0) { $0 + $1.denomination.rawValue * $1.count }, 59_070)
        let belowHundred = try XCTUnwrap(Decimal(string: "99.999999999999999999"))
        XCTAssertFalse(TryCashBreakdown(amount: belowHundred).visiblePieces.contains { $0.denomination == .hundred })
        XCTAssertEqual(TryCashBreakdown(amount: 100).visiblePieces.map(\.denomination), [.hundred])
        XCTAssertTrue(TryCashBreakdown(amount: 0).entries.isEmpty)
    }

    func testCashStackDisplaysEveryCoinUntilItExchangesForNextDenomination() {
        func visible(_ amount: Decimal) -> [TryRMBDenomination] {
            TryCashBreakdown(amount: amount).visiblePieces.map(\.denomination)
        }
        XCTAssertEqual(visible(0.49), [.oneJiao, .oneJiao, .oneJiao, .oneJiao])
        XCTAssertEqual(visible(0.50), [.fiveJiao])
        XCTAssertEqual(visible(0.99), [.oneJiao, .oneJiao, .oneJiao, .oneJiao, .fiveJiao])
        XCTAssertEqual(visible(1), [.one])
    }

    func testPaycheckForecastWithholdsOnlyThisMonthsTaxAcrossBracket() throws {
        var estimate = TryPaycheckEstimate()
        estimate.month = hangzhou(12, 1)
        estimate.grossPay = 12_000
        estimate.socialInsurance = 500
        estimate.housingFund = 500
        estimate.additionalDeduction = 300
        estimate.otherDeduction = 200
        estimate.previousTaxableIncome = 143_000
        estimate.previousWithheldTax = 11_780

        let result = try XCTUnwrap(estimate.forecast(for: hangzhou(12, 20)))
        XCTAssertEqual(result.incomeTax, 1_000)
        XCTAssertEqual(result.netPay, 10_000)
        XCTAssertNil(estimate.forecast(for: hangzhou(11, 30)))
    }

    func testPayrollSettingsRoundTripAndCustomHours() throws {
        var payroll = TryPayroll()
        payroll.monthlySalary = Decimal(string: "17250.45")!
        payroll.schedule.end = 17 * 60 + 30
        let restored = TryPayroll(stored: try JSONEncoder().encode(payroll))
        XCTAssertEqual(restored, payroll)
        XCTAssertEqual(restored.snapshot(at: hangzhou(12, 1, 12, 30)).todaySeconds, 10_800)
        XCTAssertEqual(restored.snapshot(at: hangzhou(12, 1, 19)).todaySeconds, 28_800)
        XCTAssertFalse(TryPayroll(stored: Data()).isConfigured)
    }

    func testEarlierScheduleLoadsWithEveningEndAndKeepsSalary() throws {
        let legacy = Data(#"{"monthlySalary":24150,"schedule":{"start":600,"end":1110,"hasBreak":true,"breakStart":720,"breakEnd":780}}"#.utf8)
        let restored = TryPayroll(stored: legacy)
        XCTAssertEqual(restored.monthlySalary, 24_150)
        XCTAssertEqual(restored.schedule, TryPayrollSchedule())
        XCTAssertEqual(restored.snapshot(at: hangzhou(12, 1, 12, 30)).today, 300)
        XCTAssertEqual(restored.snapshot(at: hangzhou(12, 1, 20)).today, 1_050)
    }
}
