import SwiftUI
import SwiftData

struct OverviewView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.isSwipingLeft) private var isSwipingLeft
    @Environment(\.colorScheme) private var colorScheme
    private var glassTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 0)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }

    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]
    @Query(sort: \IncomeItem.title) private var allIncomes: [IncomeItem]
    @Query(sort: \CategoryDefinition.sortOrder) private var allCategories: [CategoryDefinition]
    @Query(sort: \ExpenseItem.title) private var allExpenses: [ExpenseItem]
    @Query(sort: \LoanItem.principalEUR, order: .reverse) private var allLoans: [LoanItem]
    @Query(sort: \WealthPillar.currentValueEUR, order: .reverse) private var allPillars: [WealthPillar]

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String
    @Binding var activeProfileID: String
    @Binding var selectedTab: Int

    @AppStorage("hideBalances") private var hideBalances = false
    @State private var showAddPillar = false
    @State private var editingPillar: WealthPillar?

    private var currentProfileId: UUID {
        LaunchDummySeedData.resolveActiveProfile(profiles: profiles, activeProfileID: activeProfileID)?.id ?? LaunchDummySeedData.unownedID
    }
    private var incomes: [IncomeItem] { allIncomes.filter { $0.profileId == currentProfileId } }
    private var categories: [CategoryDefinition] { allCategories.filter { $0.profileId == currentProfileId } }
    private var expenses: [ExpenseItem] { allExpenses.filter { $0.profileId == currentProfileId } }
    private var loans: [LoanItem] { allLoans.filter { $0.profileId == currentProfileId } }
    private var pillars: [WealthPillar] { allPillars.filter { $0.profileId == currentProfileId } }
    private var sampleItemCount: Int {
        incomes.filter { $0.isSampleData }.count +
        expenses.filter { $0.isSampleData }.count +
        loans.filter { $0.isSampleData }.count +
        pillars.filter { $0.isSampleData }.count
    }

    private var currency: AppCurrency {
        AppCurrency(rawValue: currencyRaw) ?? .eur
    }

    private var totals: BudgetTotals {
        BudgetTotals(incomes: incomes, expenses: expenses, categories: categories, loans: loans, pillars: pillars)
    }
    private var nonHouseCredits: [LoanItem] { loans.filter { !$0.isHouseCredit } }
    private var houseCredits: [LoanItem] { loans.filter { $0.isHouseCredit } }
    private var totalIncomeEUR: Double { totals.incomeEUR }
    private var nonHouseCreditEMIsEUR: Double { totals.otherLoanPaymentsEUR }
    private var houseCreditInterestEUR: Double { totals.mortgageInterestEUR }
    private var houseCreditPrincipalEUR: Double { totals.mortgagePrincipalEUR }
    private var totalOutflowEUR: Double { totals.outflowEUR }
    private var netCashflowEUR: Double { totals.netCashflowEUR }
    private var investmentTotalEUR: Double { totals.investmentEUR }
    private var savingsRatePct: Double { totals.investmentRatePct }
    private var totalGrossWealthEUR: Double { totals.grossWealthEUR }
    private var totalDebtEUR: Double { totals.debtEUR }
    private var netWorthEUR: Double { totals.netWorthEUR }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    SampleDataWarningBanner(sampleCount: sampleItemCount)
                    netWorthHeader
                    moneyFlowCard
                    nextStepCard
                    wealthCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(
                glassTheme.ambientGlassGradient
                    .ignoresSafeArea()
            )
            .navigationBarTitleDisplayMode(.large)
            .navigationTitle("Home")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ProfileToolbarButton(activeProfileID: $activeProfileID)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        hideBalances.toggle()
                    } label: {
                        Image(systemName: hideBalances ? "eye.slash" : "eye")
                    }
                    .accessibilityLabel(hideBalances ? "Show balances" : "Hide balances")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    CurrencyToggleButton(currencyRaw: $currencyRaw)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddPillar = true
                    } label: {
                        Label("Add Wealth", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
            .sheet(isPresented: $showAddPillar) {
                WealthPillarEditorSheet(
                    modeTitle: "Add Wealth Position",
                    currency: currency,
                    eurToInr: marketService.eurInrRate,
                    initialPillar: nil
                ) { name, category, currentEUR, projectedEUR in
                    context.insert(
                        WealthPillar(
                            profileId: currentProfileId,
                            isSampleData: false,
                            name: name,
                            category: category,
                            currentValueEUR: currentEUR,
                            projected2030EUR: projectedEUR
                        )
                    )
                    try? context.save()
                }
            }
            .sheet(item: $editingPillar) { pillar in
                WealthPillarEditorSheet(
                    modeTitle: "Edit Wealth Position",
                    currency: currency,
                    eurToInr: marketService.eurInrRate,
                    initialPillar: pillar
                ) { name, category, currentEUR, projectedEUR in
                    pillar.name = name
                    pillar.category = category
                    pillar.currentValueEUR = currentEUR
                    pillar.projected2030EUR = projectedEUR
                    pillar.isSampleData = false
                    try? context.save()
                }
            }
        }
    }

    private func money(_ eur: Double) -> String {
        MoneyFormatter.format(eur, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0)
    }

    private var netWorthHeader: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Net worth")
                .font(.footnote)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            Text(money(netWorthEUR))
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text("\(money(totalGrossWealthEUR)) owned, \(money(totalDebtEUR)) owed")
                .font(.footnote)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private struct FlowPart: Identifiable {
        var id: String { name }
        let name: String
        let eur: Double
        let color: Color
    }

    private var flowParts: [FlowPart] {
        let hobbyIDs = Set(categories.filter { $0.name.lowercased().contains("hobbi") }.map(\.id))
        let investmentIDs = Set(categories.filter { $0.isInvestmentCategory }.map(\.id))
        let hobbies = expenses
            .filter { !investmentIDs.contains($0.categoryId) }
            .filter { hobbyIDs.contains($0.categoryId) || $0.title.lowercased().contains("hobbi")
                || $0.categoryNameSnapshot.lowercased().contains("hobbi") }
            .reduce(0) { $0 + $1.monthlyNormalizedAmountEUR }
        let living = max(0, totals.expenseEntriesEUR - totals.plannedInvestmentsEUR - hobbies)
        return [
            FlowPart(name: "Bills and living", eur: living, color: AppTheme.mistBlue),
            FlowPart(name: "Hobbies", eur: hobbies, color: AppTheme.coolMuted),
            FlowPart(name: "Loans", eur: nonHouseCreditEMIsEUR + houseCreditInterestEUR, color: AppTheme.bronze),
            FlowPart(name: "Invested", eur: investmentTotalEUR, color: SleekBluePalette.positiveGreen),
            FlowPart(name: "Left to use", eur: max(0, netCashflowEUR), color: SleekBluePalette.borderBlue)
        ].filter { $0.eur > 0 }
    }

    private var moneyFlowCard: some View {
        let base = max(totalIncomeEUR, totalOutflowEUR)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Where this month’s \(money(totalIncomeEUR)) goes")
                .font(.subheadline.weight(.bold))
            SegmentBar(segments: flowParts.map { BarSegment(value: $0.eur, color: $0.color) }, height: 26)
            ForEach(flowParts) { part in
                Divider()
                ValueRow(dot: part.color, title: part.name,
                         subtitle: base > 0 ? String(format: "%.0f%%", part.eur / base * 100) : nil,
                         value: money(part.eur))
            }
            if netCashflowEUR < 0 {
                Text("Over budget by \(money(-netCashflowEUR))")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(SleekBluePalette.negativeRed)
            }
        }
        .card()
    }

    private var retirementPlan: RetirementPlan? {

        guard let p = LaunchDummySeedData.resolveActiveProfile(profiles: profiles, activeProfileID: activeProfileID),
              let age = p.currentAge else { return nil }
        let latest = Double(max(age, p.officialRetirementAge))
        return RetirementPlan(
            currentAge: age, retirementAge: min(max(p.retirementAge, Double(age)), latest),
            lifeExpectancy: p.lifeExpectancy, monthlyNeedTodayEUR: p.monthlyNeedTodayEUR,
            preReturnPct: p.preReturnPct, postReturnPct: p.postReturnPct, inflationPct: p.inflationPct,
            liquidEUR: totals.liquidWealthEUR, monthlyInvestmentEUR: totals.plannedInvestmentsEUR)
    }

    private var nextStep: (text: String, button: String, tab: Int) {
        if totalIncomeEUR <= 0 {
            return ("Add your monthly income to see what is left each month.", "Open budget", 1)
        }
        if netCashflowEUR < 0 {
            return ("You spend \(money(-netCashflowEUR)) more than you earn each month.", "Open budget", 1)
        }
        guard let plan = retirementPlan else {
            return ("Add your birth year in your profile to check your retirement plan.", "Open the plan", 3)
        }
        if case let gap = plan.monthlyGapEUR, gap > 0 {
            return ("Investing \(money(gap)) more each month would close your retirement gap.", "See the plan", 3)
        }
        return ("Your current investing covers your retirement goal.", "See the plan", 3)
    }

    private var nextStepCard: some View {
        let step = nextStep
        return VStack(alignment: .leading, spacing: 10) {
            Text("Your next step")
                .font(.subheadline.weight(.bold))
            Text(step.text)
                .font(.footnote)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            Button(step.button) { selectedTab = step.tab }
                .buttonStyle(PrimaryButtonStyle())
        }
        .card()
    }

    private func color(for pillar: WealthPillar) -> Color {
        let palette = [SleekBluePalette.positiveGreen, AppTheme.bronze, AppTheme.warmAmber,
                       AppTheme.coolMuted, AppTheme.slateBlue, AppTheme.mistBlue]
        let index = pillars.firstIndex { $0.id == pillar.id } ?? 0
        return palette[index % palette.count]
    }

    private var wealthCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("What you own")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button {
                    showAddPillar = true
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                }
            }
            if pillars.isEmpty {
                Text("Add your investments, pension, property or cash to see your net worth.")
                    .font(.footnote)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            } else {
                SegmentBar(segments: pillars.map { BarSegment(value: $0.currentValueEUR, color: color(for: $0)) })
                VStack(spacing: 10) {
                    ForEach(pillars) { pillar in
                        SwipeToDeleteContainer(
                            entryTitle: pillar.name,
                            cornerRadius: 12
                        ) {
                            context.delete(pillar); try? context.save()
                        } content: {
                            Button {
                                if !isSwipingLeft {
                                    editingPillar = pillar
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Circle()
                                        .fill(color(for: pillar))
                                        .frame(width: 10, height: 10)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(pillar.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(SleekBluePalette.darkBlueInk)
                                        Text(pillar.category)
                                            .font(.caption)
                                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(MoneyFormatter.format(pillar.currentValueEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                            .font(.subheadline.bold())
                                            .foregroundStyle(SleekBluePalette.darkBlueInk)
                                            .monospacedDigit()
                                        if pillar.projected2030EUR > 0 {
                                            let projFmt = MoneyFormatter.format(pillar.projected2030EUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0)
                                            Text("2030 Est: \(projFmt)")
                                                .font(.caption2)
                                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                                                .monospacedDigit()
                                        }
                                    }
                                    Image(systemName: "pencil")
                                        .font(.caption)
                                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Edit Position") {
                                    editingPillar = pillar
                                }
                                Button("Delete Position", role: .destructive) {
                                    context.delete(pillar)
                                    try? context.save()
                                }
                            }
                        }
                    }
                }
            }
        }
        .card()
    }

}



private struct WealthPillarEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let modeTitle: String
    let currency: AppCurrency
    let eurToInr: Double

    @State private var name: String
    @State private var category: String
    @State private var currentValueStr: String
    @State private var projected2030Str: String

    private let categoryOptions = [
        "Investments",
        "Pension",
        "Real Estate",
        "Cash & Gold",
        "Other Assets"
    ]

    let onSave: (String, String, Double, Double) -> Void

    init(
        modeTitle: String,
        currency: AppCurrency,
        eurToInr: Double,
        initialPillar: WealthPillar?,
        onSave: @escaping (String, String, Double, Double) -> Void
    ) {
        self.modeTitle = modeTitle
        self.currency = currency
        self.eurToInr = eurToInr
        self.onSave = onSave

        if let p = initialPillar {
            _name = State(initialValue: p.name)
            _category = State(initialValue: p.category)
            let curDisp = currency == .eur ? p.currentValueEUR : p.currentValueEUR * eurToInr
            let projDisp = currency == .eur ? p.projected2030EUR : p.projected2030EUR * eurToInr
            _currentValueStr = State(initialValue: String(format: "%.2f", curDisp))
            _projected2030Str = State(initialValue: p.projected2030EUR > 0 ? String(format: "%.2f", projDisp) : "")
        } else {
            _name = State(initialValue: "")
            _category = State(initialValue: "Investments")
            _currentValueStr = State(initialValue: "")
            _projected2030Str = State(initialValue: "")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Wealth Position") {
                    TextField("Name (e.g., ETF Portfolio, Pension, House Valuation)", text: $name)
                    Picker("Asset Class", selection: $category) {
                        ForEach(categoryOptions, id: \.self) { opt in
                            Text(opt).tag(opt)
                        }
                    }
                }

                Section("Valuation (\(currency.symbol))") {
                    TextField("Current Position Value (\(currency.symbol))", text: $currentValueStr)
                        .keyboardType(.decimalPad)
                    TextField("Optional Projected 2030 Value (\(currency.symbol))", text: $projected2030Str)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle(modeTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmedName = name.trimmingCharacters(in: .whitespaces)
                        if let cur = AmountParser.parse(currentValueStr), !trimmedName.isEmpty {
                            let divisor = (currency == .eur || eurToInr <= 0) ? 1.0 : eurToInr
                            let proj = AmountParser.parse(projected2030Str) ?? 0
                            onSave(trimmedName, category, cur / divisor, proj / divisor)
                            dismiss()
                        }
                    }
                    .disabled(AmountParser.parse(currentValueStr) == nil || (!projected2030Str.isEmpty && AmountParser.parse(projected2030Str) == nil) || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
