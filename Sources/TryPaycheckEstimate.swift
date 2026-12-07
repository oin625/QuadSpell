import Foundation

struct TryPaycheckEstimate: Codable, Equatable {
    static let storageKey = "try.payroll.paycheckEstimate"

    var month = Date()
    var grossPay: Decimal = 0
    var socialInsurance: Decimal = 0
    var housingFund: Decimal = 0
    var additionalDeduction: Decimal = 0
    var otherDeduction: Decimal = 0
    var previousTaxableIncome: Decimal = 0
    var previousWithheldTax: Decimal = 0
    var cumulativeTaxRelief: Decimal = 0

    struct Result {
        let incomeTax: Decimal
        let netPay: Decimal
    }

    private static let brackets: [(upper: Decimal, rate: Decimal, quickDeduction: Decimal)] = [
        (36_000, 0.03, 0), (144_000, 0.10, 2_520), (300_000, 0.20, 16_920),
        (420_000, 0.25, 31_920), (660_000, 0.30, 52_920), (960_000, 0.35, 85_920),
    ]

    var isValid: Bool {
        TryPayroll.isValidSalary(grossPay) &&
        [socialInsurance, housingFund, additionalDeduction, otherDeduction, previousWithheldTax, cumulativeTaxRelief]
            .allSatisfy { $0 >= 0 && $0 <= 999_999_999.99 }
        && previousTaxableIncome >= -999_999_999.99 && previousTaxableIncome <= 999_999_999.99
        && socialInsurance + housingFund <= grossPay
    }

    func forecast(for date: Date) -> Result? {
        guard isValid, TryPayroll.calendar.isDate(month, equalTo: date, toGranularity: .month) else { return nil }
        let taxable = max(0, previousTaxableIncome + grossPay - 5_000 - socialInsurance - housingFund
                         - additionalDeduction - otherDeduction)
        let bracket = Self.brackets.first { taxable <= $0.upper }
        var exactTax = max(0, taxable * (bracket?.rate ?? 0.45) - (bracket?.quickDeduction ?? 181_920) - cumulativeTaxRelief)
        var cumulativeTax = Decimal()
        NSDecimalRound(&cumulativeTax, &exactTax, 2, .plain)
        let incomeTax = max(0, cumulativeTax - previousWithheldTax)
        return Result(incomeTax: incomeTax, netPay: grossPay - socialInsurance - housingFund - incomeTax)
    }
}
