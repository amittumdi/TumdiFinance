import SwiftUI
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

struct MoneyCheckupView: View {
    @ObservedObject var marketService: MarketDataService
    let currencyRaw: String
    let activeProfileID: String
    @Binding var selectedTab: Int

    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]
    @Query private var allIncomes: [IncomeItem]
    @Query private var allExpenses: [ExpenseItem]
    @Query private var allCategories: [CategoryDefinition]
    @Query private var allLoans: [LoanItem]
    @Query private var allPillars: [WealthPillar]

    @State private var extraInvestingEUR: Double = 0
    @State private var extraRepaymentEUR: Double = 0
    @State private var explanation = ""
    @State private var isExplaining = false

    private var profile: UserProfile? {
        LaunchDummySeedData.resolveActiveProfile(profiles: profiles, activeProfileID: activeProfileID)
    }
    private var loans: [LoanItem] { allLoans.filter { $0.profileId == profile?.id } }
    private var totals: BudgetTotals {
        BudgetTotals(
            incomes: allIncomes.filter { $0.profileId == profile?.id },
            expenses: allExpenses.filter { $0.profileId == profile?.id },
            categories: allCategories.filter { $0.profileId == profile?.id },
            loans: loans,
            pillars: allPillars.filter { $0.profileId == profile?.id })
    }
    private var costliestLoan: LoanItem? {
        loans.filter { $0.currentRemainingBalanceEUR > 0.5 }.max { $0.annualInterestRate < $1.annualInterestRate }
    }

    private var plan: RetirementPlan? {
        guard let p = profile, let age = p.currentAge else { return nil }
        let latest = Double(max(age, p.officialRetirementAge))
        return RetirementPlan(
            currentAge: age, retirementAge: min(max(p.retirementAge, Double(age)), latest),
            lifeExpectancy: p.lifeExpectancy, monthlyNeedTodayEUR: p.monthlyNeedTodayEUR,
            preReturnPct: p.preReturnPct, postReturnPct: p.postReturnPct, inflationPct: p.inflationPct,
            liquidEUR: totals.liquidWealthEUR, monthlyInvestmentEUR: totals.plannedInvestmentsEUR)
    }

    private func money(_ eur: Double) -> String {
        MoneyFormatter.format(eur, currency: AppCurrency(rawValue: currencyRaw) ?? .eur,
                              eurToInr: marketService.eurInrRate, decimals: 0)
    }

    private var checks: [MoneyCheck] {
        MoneyCheckup.checks(
            totals: totals, plan: plan, loanName: costliestLoan?.name,
            loanRatePct: (costliestLoan?.annualInterestRate ?? 0) * 100, money: money)
    }

    private func color(_ status: CheckStatus) -> Color {
        switch status {
        case .good: return SleekBluePalette.positiveGreen
        case .watch: return AppTheme.warmAmber
        case .act: return SleekBluePalette.negativeRed
        case .missing: return SleekBluePalette.borderBlue
        }
    }

    private func label(_ status: CheckStatus) -> String {
        switch status {
        case .good: return "Good"
        case .watch: return "Watch"
        case .act: return "Act"
        case .missing: return "Needs data"
        }
    }

    var body: some View {
        let items = checks
        let urgent = items.sorted { $0.status.rawValue < $1.status.rawValue }.first { $0.status != .good }

        ScrollView {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(items.filter { $0.status == .good }.count) of \(items.count) checks look good")
                        .font(.title2.bold())
                    SegmentBar(segments: items.map { BarSegment(value: 1, color: color($0.status)) })
                    if let urgent {
                        Text("Start here: \(urgent.title). \(urgent.action)")
                            .font(.footnote)
                        if let tab = urgent.tab {
                            Button(tab == 3 ? "Open Plan" : "Open Budget") { selectedTab = tab }
                                .buttonStyle(PrimaryButtonStyle())
                        }
                    }
                }
                .card()

                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.title).font(.subheadline.weight(.bold))
                            Spacer()
                            Text(label(item.status))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(item.status == .missing ? SleekBluePalette.navyMutedInk : color(item.status))
                        }
                        Text(item.value).font(.title3.weight(.semibold)).monospacedDigit()
                        Text(item.meaning)
                            .font(.caption)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                        if item.status != .good {
                            Text(item.action).font(.footnote)
                        }
                    }
                    .card()
                }

                whatIfCard
                explanationCard(items)

                Text("General yardsticks, not financial advice.")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
            .padding(16)
        }
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
        .navigationTitle("Money Check-up")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var whatIfCard: some View {
        if plan != nil || costliestLoan != nil {
            VStack(alignment: .leading, spacing: 10) {
                Text("What if?").font(.subheadline.weight(.bold))

                if let plan {
                    Text("Invest \(money(extraInvestingEUR)) more each month").font(.footnote)
                    Slider(value: $extraInvestingEUR, in: 0...2000, step: 50)
                    let extra = MoneyCheckup.futureValue(
                        monthly: extraInvestingEUR, annualReturnPct: profile?.preReturnPct ?? 0,
                        years: plan.yearsToRetire)
                    let covered = plan.requiredCorpusEUR > 0
                        ? min(100, (plan.projectedLiquidEUR + extra) / plan.requiredCorpusEUR * 100) : 100
                    ValueRow(title: "Added by retirement", value: money(extra))
                    ValueRow(title: "Goal covered by today’s savings plus this extra",
                             value: String(format: "%.0f%%", covered))
                }

                if let loan = costliestLoan {
                    Divider()
                    Text("Repay \(money(extraRepaymentEUR)) more each month on \(loan.name)").font(.footnote)
                    Slider(value: $extraRepaymentEUR, in: 0...2000, step: 50)
                    let normal = MoneyCheckup.payoff(
                        balance: loan.currentRemainingBalanceEUR, annualRate: loan.annualInterestRate,
                        payment: loan.monthlyEMI_EUR)
                    let faster = MoneyCheckup.payoff(
                        balance: loan.currentRemainingBalanceEUR, annualRate: loan.annualInterestRate,
                        payment: loan.monthlyEMI_EUR + extraRepaymentEUR)
                    if let normal, let faster {
                        ValueRow(title: "Debt-free sooner by", value: "\(normal.months - faster.months) months")
                        ValueRow(title: "Interest saved", value: money(normal.interest - faster.interest))
                    } else {
                        Text("The current payment does not repay this loan.").font(.footnote)
                    }
                }
            }
            .card()
        }
    }

    @ViewBuilder
    private func explanationCard(_ items: [MoneyCheck]) -> some View {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability {
            VStack(alignment: .leading, spacing: 8) {
                Text("In plain words").font(.subheadline.weight(.bold))
                if !explanation.isEmpty {
                    Text(explanation).font(.footnote)
                }
                Button(isExplaining ? "Writing…" : "Explain my check-up") {
                    Task { await explain(items) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(isExplaining)
                Text("Written on this iPhone by Apple’s model. It can make mistakes, so trust the figures above.")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
            .card()
        }
        #endif
    }

    #if canImport(FoundationModels)
    private func explain(_ items: [MoneyCheck]) async {
        isExplaining = true
        defer { isExplaining = false }
        let facts = items.map { "\($0.title): \($0.value) (\(label($0.status))). \($0.meaning)" }
            .joined(separator: "\n")
        do {
            let session = LanguageModelSession(instructions: "Explain a personal money check-up in at most four short sentences of everyday English. Use only the facts given. Never invent numbers or recommend products.")
            explanation = try await session.respond(to: facts).content
        } catch {
            explanation = "The on-device model could not answer just now."
        }
    }
    #endif
}
