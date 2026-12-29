import Foundation

enum CheckStatus: Int {
    case act, watch, missing, good
}

struct MoneyCheck: Identifiable {
    let id: String
    let title: String
    let value: String
    let status: CheckStatus
    /// What was measured and the yardstick used.
    let meaning: String
    let action: String
    /// Tab where the person can work on it: 1 Budget, 3 Plan.
    let tab: Int?
}

/// Five plain yardsticks applied to the person's own figures. All calculated, nothing guessed.
enum MoneyCheckup {
    static func checks(
        totals: BudgetTotals, plan: RetirementPlan?,
        loanName: String?, loanRatePct: Double, money: (Double) -> String
    ) -> [MoneyCheck] {
        var list: [MoneyCheck] = []
        let hasIncome = totals.incomeEUR > 0

        let margin = hasIncome ? totals.netCashflowEUR / totals.incomeEUR * 100 : 0
        list.append(MoneyCheck(
            id: "cashflow", title: "Spending within income",
            value: hasIncome ? "\(money(totals.netCashflowEUR)) left" : "No income yet",
            status: !hasIncome ? .missing : margin < 0 ? .act : margin < 10 ? .watch : .good,
            meaning: "Good when at least 10% of income is left each month.",
            action: hasIncome ? "Look for the largest category you can reduce." : "Add your monthly income.",
            tab: 1))

        // Spending that must continue if income stops: everything except planned investing.
        let spending = max(0, totals.outflowEUR - totals.plannedInvestmentsEUR - totals.mortgagePrincipalEUR)
            + totals.mortgagePrincipalEUR
        let months = spending > 0 ? totals.liquidWealthEUR / spending : 0
        list.append(MoneyCheck(
            id: "buffer", title: "Safety buffer",
            value: spending > 0 ? String(format: "%.1f months", months) : "No expenses yet",
            status: spending <= 0 ? .missing : months < 3 ? .act : months < 6 ? .watch : .good,
            meaning: "How long cash and investments you can sell would cover spending. Good from 6 months. Investments can lose value.",
            action: spending > 0 ? "Build up savings until they cover 6 months." : "Add your regular expenses.",
            tab: 1))

        let rate = totals.investmentRatePct
        list.append(MoneyCheck(
            id: "investing", title: "Investing rate",
            value: hasIncome ? String(format: "%.0f%% of income", rate) : "No income yet",
            status: !hasIncome ? .missing : rate < 10 ? .act : rate < 20 ? .watch : .good,
            meaning: "Includes mortgage repayment. Good from 20%.",
            action: "Raise your monthly investment by a small step.",
            tab: 1))

        let debtShare = totals.grossWealthEUR > 0 ? totals.debtEUR / totals.grossWealthEUR * 100 : 0
        let hasDebt = totals.debtEUR > 0.5
        list.append(MoneyCheck(
            id: "debt", title: "Debt",
            value: hasDebt ? "\(money(totals.debtEUR)) owed" : "No debt",
            status: !hasDebt ? .good : loanRatePct >= 7 ? .act : (loanRatePct >= 4.5 || debtShare > 60) ? .watch : .good,
            meaning: hasDebt
                ? "Highest rate is \(String(format: "%.2f%%", loanRatePct)) on \(loanName ?? "a loan"). Watch from 4.5%, act from 7%."
                : "Nothing to repay.",
            action: "Check whether extra repayments on \(loanName ?? "the costliest loan") are free of charge.",
            tab: nil))

        if let plan {
            let gap = plan.monthlyGapEUR
            list.append(MoneyCheck(
                id: "retirement", title: "Retirement",
                value: gap > 0 ? "\(money(gap)) a month short" : "On track",
                status: gap <= 0 ? .good : gap <= plan.requiredMonthlyEUR * 0.25 ? .watch : .act,
                meaning: "Compares your monthly investing with what your plan needs.",
                action: "Try a later retirement age or more monthly investing in Plan.",
                tab: 3))
        } else {
            list.append(MoneyCheck(
                id: "retirement", title: "Retirement", value: "Birth year missing", status: .missing,
                meaning: "Your age is needed to check the plan.",
                action: "Add your birth year in your profile.", tab: 3))
        }
        return list
    }

    /// Months and total interest until a loan is repaid; nil if the payment never clears it.
    static func payoff(balance: Double, annualRate: Double, payment: Double) -> (months: Int, interest: Double)? {
        var left = balance
        var interest = 0.0
        var months = 0
        while left > 0.01 {
            let cost = left * annualRate / 12
            guard payment > cost, months < 1_200 else { return nil }
            interest += cost
            left -= min(left, payment - cost)
            months += 1
        }
        return (months, interest)
    }

    /// Value at retirement of an extra amount invested every month.
    static func futureValue(monthly: Double, annualReturnPct: Double, years: Double) -> Double {
        let months = max(0, years * 12)
        let rate = annualReturnPct / 1200
        if rate <= 0.00001 { return monthly * months }
        return monthly * (pow(1 + rate, months) - 1) / rate
    }
}
