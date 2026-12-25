import Foundation

/// Single source of truth for monthly budget totals, loan payments,
/// and Annuity Due retirement math across Overview, Monthly, Plan, and AI views.
enum FinancialTotalsService {
    struct MonthlyBudgetSummary: Equatable {
        let totalInflowEUR: Double
        let totalOutflowEUR: Double
        let totalLoanPaymentEUR: Double
        let netBalanceEUR: Double
    }

    static func computeMonthlySummary(
        incomes: [IncomeItem],
        expenses: [ExpenseItem],
        loans: [LoanItem]
    ) -> MonthlyBudgetSummary {
        let inflow = incomes.reduce(into: 0.0) { acc, item in
            acc += item.monthlyAmountEUR
        }
        let baseExpense = expenses.reduce(into: 0.0) { acc, item in
            acc += item.monthlyNormalizedAmountEUR
        }
        let activeLoanMonthly = loans
            .filter { $0.currentRemainingBalanceEUR > 0.01 }
            .reduce(into: 0.0) { acc, loan in
                acc += loan.activeMonthlyEMI_EUR
            }
        let outflow = baseExpense + activeLoanMonthly
        return MonthlyBudgetSummary(
            totalInflowEUR: inflow,
            totalOutflowEUR: outflow,
            totalLoanPaymentEUR: activeLoanMonthly,
            netBalanceEUR: inflow - outflow
        )
    }

    /// Annuity Due retirement corpus required at retirement age (Period 0 withdrawal).
    static func requiredCorpusAtRetirement(
        monthlyNeedTodayEUR: Double,
        yearsToRetire: Double,
        yearsInRetirement: Double,
        postReturnPct: Double,
        inflationPct: Double
    ) -> Double {
        let r = postReturnPct / 100.0
        let g = inflationPct / 100.0
        let inflatedMonthly = monthlyNeedTodayEUR * pow(1.0 + g, max(0.0, yearsToRetire))
        let firstYearCF = inflatedMonthly * 12.0
        let n = max(1.0, yearsInRetirement)
        if abs(r - g) < 0.0001 {
            return firstYearCF * n
        }
        return firstYearCF * (1.0 - pow((1.0 + g) / (1.0 + r), n)) / (r - g) * (1.0 + r)
    }
}
