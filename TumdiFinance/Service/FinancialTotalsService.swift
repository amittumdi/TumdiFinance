import Foundation

/// The one place where budget, wealth and retirement totals are calculated.
/// Screens pass in the active profile's records and only display the results.
struct BudgetTotals {
    let incomeEUR: Double
    let expenseEntriesEUR: Double
    let otherLoanPaymentsEUR: Double
    let mortgageInterestEUR: Double
    let mortgagePrincipalEUR: Double
    /// Entries in investment categories, without mortgage principal.
    let plannedInvestmentsEUR: Double
    let grossWealthEUR: Double
    let liquidWealthEUR: Double
    let debtEUR: Double

    var loanPaymentsEUR: Double { otherLoanPaymentsEUR + mortgageInterestEUR + mortgagePrincipalEUR }
    var outflowEUR: Double { expenseEntriesEUR + loanPaymentsEUR }
    var netCashflowEUR: Double { incomeEUR - outflowEUR }
    var investmentEUR: Double { plannedInvestmentsEUR + mortgagePrincipalEUR }
    var investmentRatePct: Double { incomeEUR > 0 ? investmentEUR / incomeEUR * 100 : 0 }
    var netWorthEUR: Double { grossWealthEUR - debtEUR }

    init(
        incomes: [IncomeItem] = [],
        expenses: [ExpenseItem] = [],
        categories: [CategoryDefinition] = [],
        loans: [LoanItem] = [],
        pillars: [WealthPillar] = []
    ) {
        incomeEUR = incomes.reduce(0) { $0 + $1.monthlyAmountEUR }
        expenseEntriesEUR = expenses.reduce(0) { $0 + $1.monthlyNormalizedAmountEUR }
        otherLoanPaymentsEUR = loans.reduce(0) { $0 + $1.standardEMIAllocationEUR }
        mortgageInterestEUR = loans.reduce(0) { $0 + $1.houseExpenseAllocationEUR }
        mortgagePrincipalEUR = loans.reduce(0) { $0 + $1.investmentAllocationEUR }
        let investmentIDs = Set(categories.filter { $0.isInvestmentCategory }.map { $0.id })
        plannedInvestmentsEUR = expenses
            .filter { investmentIDs.contains($0.categoryId) }
            .reduce(0) { $0 + $1.monthlyNormalizedAmountEUR }
        grossWealthEUR = pillars.reduce(0) { $0 + $1.currentValueEUR }
        liquidWealthEUR = pillars
            .filter { Self.isLiquid(name: $0.name, category: $0.category) }
            .reduce(0) { $0 + $1.currentValueEUR }
        debtEUR = loans.reduce(0) { $0 + $1.currentRemainingBalanceEUR }
    }

    /// Pensions and property cannot be sold to fund monthly spending.
    static func isLiquid(name: String, category: String) -> Bool {
        let text = "\(category) \(name)".lowercased()
        let illiquid = ["pension", "riester", "rürup", "ruerup", "bav", "real estate", "immobil",
                        "house", "home", "property", "apartment"]
        return !illiquid.contains { text.contains($0) }
    }
}

enum FinancialTotalsService {
    /// Corpus needed at retirement, withdrawing at the start of each year (annuity due).
    static func requiredCorpusAtRetirement(
        monthlyNeedTodayEUR: Double,
        yearsToRetire: Double,
        yearsInRetirement: Double,
        postReturnPct: Double,
        inflationPct: Double
    ) -> Double {
        let r = postReturnPct / 100.0
        let g = inflationPct / 100.0
        let firstYear = monthlyNeedTodayEUR * pow(1 + g, max(0, yearsToRetire)) * 12
        let n = max(1, yearsInRetirement)
        if abs(r - g) < 0.0001 { return firstYear * n }
        return firstYear * (1 - pow((1 + g) / (1 + r), n)) / (r - g) * (1 + r)
    }

    /// Monthly saving that closes a gap by retirement.
    static func requiredMonthlyContribution(gapEUR: Double, yearsToRetire: Double, preReturnPct: Double) -> Double {
        guard gapEUR > 0 else { return 0 }
        let months = max(1, yearsToRetire * 12)
        let rate = preReturnPct / 100 / 12
        if rate <= 0.00001 { return gapEUR / months }
        return gapEUR * rate / (pow(1 + rate, months) - 1)
    }
}

struct RetirementPlan {
    let yearsToRetire: Double
    let yearsInRetirement: Double
    let requiredCorpusEUR: Double
    let projectedLiquidEUR: Double
    let requiredMonthlyEUR: Double
    let monthlyInvestmentEUR: Double

    var monthlyGapEUR: Double { requiredMonthlyEUR - monthlyInvestmentEUR }
    /// Share of the corpus covered by today's liquid investments, grown to retirement.
    var coveredPct: Double {
        requiredCorpusEUR > 0 ? min(100, projectedLiquidEUR / requiredCorpusEUR * 100) : 100
    }

    init(currentAge: Int, retirementAge: Double, lifeExpectancy: Double, monthlyNeedTodayEUR: Double,
         preReturnPct: Double, postReturnPct: Double, inflationPct: Double,
         liquidEUR: Double, monthlyInvestmentEUR: Double) {
        yearsToRetire = max(0, retirementAge - Double(currentAge))
        yearsInRetirement = max(1, lifeExpectancy - retirementAge)
        requiredCorpusEUR = FinancialTotalsService.requiredCorpusAtRetirement(
            monthlyNeedTodayEUR: monthlyNeedTodayEUR, yearsToRetire: yearsToRetire,
            yearsInRetirement: yearsInRetirement, postReturnPct: postReturnPct, inflationPct: inflationPct)
        projectedLiquidEUR = liquidEUR * pow(1 + preReturnPct / 100, yearsToRetire)
        requiredMonthlyEUR = FinancialTotalsService.requiredMonthlyContribution(
            gapEUR: max(0, requiredCorpusEUR - projectedLiquidEUR),
            yearsToRetire: yearsToRetire, preReturnPct: preReturnPct)
        self.monthlyInvestmentEUR = monthlyInvestmentEUR
    }
}
