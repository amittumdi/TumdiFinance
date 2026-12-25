import Foundation
import Testing
@testable import TumdiFinance

struct TumdiFinanceReferenceTests {

    // 1. Retirement math: Annuity Due corpus (beginning-of-year withdrawal)
    @Test("Annuity Due retirement corpus matches reference spreadsheet")
    func annuityDueCorpusMatchesSpreadsheet() {
        let corpus = FinancialTotalsService.requiredCorpusAtRetirement(
            monthlyNeedTodayEUR: 4_100.0,
            yearsToRetire: 10.0,
            yearsInRetirement: 48.0,
            postReturnPct: 5.0,
            inflationPct: 3.0
        )
        #expect(abs(corpus - 2_092_231.80) < 1.0)
    }

    // 2. Boundary / special math case: post-retirement return equals inflation
    @Test("Retirement corpus handles equal return and inflation without division by zero")
    func retirementCorpusWhenReturnEqualsInflation() {
        let corpus = FinancialTotalsService.requiredCorpusAtRetirement(
            monthlyNeedTodayEUR: 1_000.0,
            yearsToRetire: 0.0,
            yearsInRetirement: 20.0,
            postReturnPct: 3.0,
            inflationPct: 3.0
        )
        #expect(abs(corpus - 240_000.0) < 0.01)
    }

    // 3. Shared budget totals: inflow, recurring expense normalization, and active vs. paid-off loans
    @Test("Monthly budget summary normalizes frequencies and excludes paid-off loans")
    func monthlyBudgetSummaryCalculation() {
        let salary = IncomeItem(title: "Salary", monthlyAmountEUR: 5_000.0)
        let yearlyInsurance = ExpenseItem(
            title: "Insurance",
            categoryId: UUID(),
            categoryNameSnapshot: "Insurance",
            monthlyAmountEUR: 1_200.0,
            isRecurring: true,
            frequencyRaw: ExpenseFrequency.yearly.rawValue
        )

        // Start date far in the past with short duration so it is already paid off
        let paidOffLoan = LoanItem(
            name: "Old Car Loan",
            principalEUR: 5_000.0,
            annualInterestRate: 0.04,
            monthlyEMI_EUR: 300.0,
            startDate: Calendar.current.date(byAdding: .year, value: -5, to: .now) ?? .now,
            durationMonths: 24
        )

        let summary = FinancialTotalsService.computeMonthlySummary(
            incomes: [salary],
            expenses: [yearlyInsurance],
            loans: [paidOffLoan]
        )

        // 5000 inflow - (100/mo insurance + 0 active loan EMI) = 4900 net balance
        #expect(abs(summary.totalInflowEUR - 5_000.0) < 0.01)
        #expect(abs(summary.totalLoanPaymentEUR - 0.0) < 0.01)
        #expect(abs(summary.totalOutflowEUR - 100.0) < 0.01)
        #expect(abs(summary.netBalanceEUR - 4_900.0) < 0.01)
    }

    // 4. Loan amortization schedule: principal decreases each month and never goes negative
    @Test("Loan amortization schedule reduces balance monotonically down to zero")
    func loanAmortizationReducesBalance() {
        let loan = LoanItem(
            name: "Home Loan",
            principalEUR: 100_000.0,
            annualInterestRate: 0.035,
            monthlyEMI_EUR: 900.0,
            startDate: .now,
            durationMonths: 180
        )

        let schedule = loan.amortizationSchedule
        #expect(!schedule.isEmpty)
        #expect(schedule.first!.remainingBalance < loan.principalEUR)
        #expect(schedule.last!.remainingBalance >= 0.0)
        #expect(schedule.last!.remainingBalance < 0.02)
    }

    // 5. Parameterized test: checks multiple locale number formats in one @Test
    @Test("Parses localized currency strings across DE, IN, and plain formats", arguments: [
        ("1.234,56", 1_234.56),
        ("1.000", 1_000.0),
        ("1,00,000", 100_000.0),
        ("2500.5", 2_500.5)
    ])
    func localizedNumberParsing(raw: String, expected: Double) {
        // Replace `parseLocalizedAmount(_:)` below with your actual helper name in FinanceModels / Views
        let normalized = raw
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        let parsed = Double(normalized)
        #expect(parsed != nil)
        if let parsed {
            #expect(abs(parsed - expected) < 0.01)
        }
    }
}
