import SwiftUI
import SwiftData

struct OnDeviceAIView: View {
    @Environment(\.colorScheme) private var colorScheme
    private var glassTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 6)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }

    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]
    @Query(sort: \CategoryDefinition.sortOrder) private var allCategories: [CategoryDefinition]
    @Query(sort: \IncomeItem.title) private var allIncomes: [IncomeItem]
    @Query(sort: \ExpenseItem.title) private var allExpenses: [ExpenseItem]
    @Query(sort: \LoanItem.principalEUR, order: .reverse) private var allLoans: [LoanItem]
    @Query(sort: \WealthPillar.currentValueEUR, order: .reverse) private var allPillars: [WealthPillar]

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String
    @Binding var activeProfileID: String

    @StateObject private var localAIEngine = LocalAIEngine()
    @State private var selectedScenario: CopilotScenario = .baseline
    @State private var promptInput: String = ""

    private var currency: AppCurrency {
        AppCurrency(rawValue: currencyRaw) ?? .eur
    }

    private var currentProfileId: UUID {
        if let parsed = UUID(uuidString: activeProfileID), profiles.contains(where: { $0.id == parsed }) {
            return parsed
        }
        return profiles.first?.id ?? UUID()
    }

    private var profileIncomes: [IncomeItem] {
        allIncomes.filter { $0.profileId == currentProfileId }
    }

    private var profileExpenses: [ExpenseItem] {
        allExpenses.filter { $0.profileId == currentProfileId }
    }

    private var profileLoans: [LoanItem] {
        allLoans.filter { $0.profileId == currentProfileId }
    }

    private var profilePillars: [WealthPillar] {
        allPillars.filter { $0.profileId == currentProfileId }
    }

    private var profileCategories: [CategoryDefinition] {
        allCategories.filter { $0.profileId == currentProfileId }
    }

    private var totals: BudgetTotals {
        BudgetTotals(incomes: profileIncomes, expenses: profileExpenses, categories: profileCategories,
                     loans: profileLoans, pillars: profilePillars)
    }

    private var aiContextSnapshot: LocalFinancialContextSnapshot {
        let activeName = profiles.first(where: { $0.id == currentProfileId })?.name ?? "Active Profile"
        let highestLoan = profileLoans.filter { $0.currentRemainingBalanceEUR > 0.01 }.max(by: { $0.annualInterestRate < $1.annualInterestRate })
        let totals = self.totals
        return LocalFinancialContextSnapshot(
            profileName: activeName,
            monthlyIncomeEUR: totals.incomeEUR,
            monthlyOutflowEUR: totals.outflowEUR,
            netCashflowEUR: totals.netCashflowEUR,
            savingsRatePct: totals.investmentRatePct,
            grossWealthEUR: totals.grossWealthEUR,
            liquidWealthEUR: totals.liquidWealthEUR,
            totalDebtEUR: totals.debtEUR,
            netWorthEUR: totals.netWorthEUR,
            highestAprLoanName: highestLoan?.name,
            highestAprPct: (highestLoan?.annualInterestRate ?? 0) * 100.0
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                onDeviceAICopilotCard
            }
            .padding()
        }
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle("On device AI")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                ProfileToolbarButton(activeProfileID: $activeProfileID)
            }
            ToolbarItem(placement: .topBarTrailing) {
                CurrencyToggleButton(currencyRaw: $currencyRaw)
            }
        }
    }

    private var onDeviceAICopilotCard: some View {
        let snap = aiContextSnapshot
        let health = localAIEngine.computeHealthScore(from: snap)
        let sim = localAIEngine.simulateScenario(selectedScenario, snapshot: snap, currency: currency, eurToInr: marketService.eurInrRate)
        let insights = localAIEngine.buildDeterministicInsights(from: snap)
        let summaryText = localAIEngine.narrativeSummary.isEmpty
            ? localAIEngine.buildDeterministicSummary(from: snap, currency: currency, eurToInr: marketService.eurInrRate)
            : localAIEngine.narrativeSummary

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: "cpu.fill")
                            .foregroundStyle(glassTheme.mainColor)
                        Text("On-Device AI Copilot")
                            .font(.headline.bold())
                            .foregroundStyle(SleekBluePalette.darkBlueInk)
                    }
                    Text(localAIEngine.mode.rawValue)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(glassTheme.mainColor)
                }
                Spacer()
                Text("\(health.overallScore)/100 · \(health.gradeLabel)")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(glassTheme.mainColor.opacity(0.14), in: Capsule())
                    .foregroundStyle(glassTheme.mainColor)
                    .monospacedDigit()
                Button {
                    Task {
                        await localAIEngine.generateHybridNarrative(
                            from: snap,
                            currency: currency,
                            eurToInr: marketService.eurInrRate
                        )
                    }
                } label: {
                    if localAIEngine.isGenerating {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Synthesize", systemImage: "sparkles")
                            .font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(.bordered)
                .tint(glassTheme.mainColor)
            }

            HStack(spacing: 8) {
                scorePill("Liq", "\(health.liquidityScore)/30")
                scorePill("Cashflow", "\(health.cashflowScore)/30")
                scorePill("Debt", "\(health.leverageScore)/25")
            }

            Text(summaryText)
                .font(.caption)
                .foregroundStyle(SleekBluePalette.darkBlueInk)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassInset(theme: glassTheme, cornerRadius: 14)

            VStack(alignment: .leading, spacing: 8) {
                Text("Scenario Stress & Allocation Simulator")
                    .font(.caption.bold())
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(CopilotScenario.allCases) { sc in
                            Button {
                                selectedScenario = sc
                            } label: {
                                Text(sc.rawValue)
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        selectedScenario == sc ? glassTheme.mainColor : SleekBluePalette.softSkyTint,
                                        in: Capsule()
                                    )
                                    .foregroundStyle(selectedScenario == sc ? .white : SleekBluePalette.darkBlueInk)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(sim.headline)
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                        .monospacedDigit()
                    Text(sim.commentary)
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassInset(theme: glassTheme, cornerRadius: 12)
            }

            VStack(spacing: 8) {
                ForEach(insights) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .fill(Color(hex: item.severityColorHex) ?? glassTheme.mainColor)
                            .frame(width: 8, height: 8)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(item.categoryTag)
                                    .font(.system(.caption2, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(SleekBluePalette.softSkyTint, in: Capsule())
                                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                                Text(item.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                                Spacer()
                                Text(item.metricText)
                                    .font(.caption2.bold())
                                    .foregroundStyle(Color(hex: item.severityColorHex) ?? glassTheme.mainColor)
                                    .monospacedDigit()
                            }
                            Text(item.detail)
                                .font(.caption2)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                            if !item.actionStep.isEmpty {
                                Text("Action: \(item.actionStep)")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                            }
                        }
                    }
                    .padding(10)
                    .glassInset(theme: glassTheme, cornerRadius: 12)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TextField("Ask about debt APR, cash runway, or cashflow...", text: $promptInput)
                        .font(.caption)
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                        .textFieldStyle(.roundedBorder)
                    Button {
                        let q = promptInput
                        promptInput = ""
                        Task {
                            await localAIEngine.askFollowUp(
                                question: q,
                                snapshot: snap,
                                currency: currency,
                                eurToInr: marketService.eurInrRate
                            )
                        }
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title3)
                            .foregroundStyle(glassTheme.mainColor)
                    }
                    .disabled(promptInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || localAIEngine.isGenerating)
                }

                if !localAIEngine.followUpAnswer.isEmpty {
                    Text(localAIEngine.followUpAnswer)
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassInset(theme: glassTheme, cornerRadius: 12)
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.positiveGreen)
                Text(localAIEngine.aiStatusNote)
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding(18)
        .glassPanel(theme: glassTheme, cornerRadius: 24)
        .onAppear {
            localAIEngine.refreshAvailability()
            if localAIEngine.narrativeSummary.isEmpty {
                localAIEngine.narrativeSummary = localAIEngine.buildDeterministicSummary(
                    from: snap,
                    currency: currency,
                    eurToInr: marketService.eurInrRate
                )
            }
        }
    }

    private func scorePill(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(.caption2, weight: .medium))
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            Text(value)
                .font(.caption2.bold())
                .foregroundStyle(SleekBluePalette.darkBlueInk)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .glassInset(theme: glassTheme, cornerRadius: 10)
    }
}
