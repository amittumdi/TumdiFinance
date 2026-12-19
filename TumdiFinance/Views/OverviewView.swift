import SwiftUI
import SwiftData
import Charts

struct OverviewView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \IncomeItem.title) private var incomes: [IncomeItem]
    @Query(sort: \CategoryDefinition.sortOrder) private var categories: [CategoryDefinition]
    @Query(sort: \ExpenseItem.title) private var expenses: [ExpenseItem]
    @Query(sort: \LoanItem.principalEUR, order: .reverse) private var loans: [LoanItem]
    @Query(sort: \WealthPillar.currentValueEUR, order: .reverse) private var pillars: [WealthPillar]

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String

    @State private var showAddPillar = false
    @State private var editingPillar: WealthPillar?

    private var currency: AppCurrency {
        AppCurrency(rawValue: currencyRaw) ?? .eur
    }

    // MARK: - Single Source of Truth Cashflow Calculations (Matches Monthly Tab 1:1)
    private var totalIncomeEUR: Double {
        incomes.reduce(0) { $0 + $1.monthlyAmountEUR }
    }

    private var nonHouseCredits: [LoanItem] {
        loans.filter { !$0.isHouseCredit }
    }

    private var houseCredits: [LoanItem] {
        loans.filter { $0.isHouseCredit }
    }

    private var nonHouseCreditEMIsEUR: Double {
        nonHouseCredits.reduce(0) { $0 + $1.standardEMIAllocationEUR }
    }

    private var houseCreditInterestEUR: Double {
        houseCredits.reduce(0) { $0 + $1.houseExpenseAllocationEUR }
    }

    private var houseCreditPrincipalEUR: Double {
        houseCredits.reduce(0) { $0 + $1.investmentAllocationEUR }
    }

    private func syncedExtraEUR(for category: CategoryDefinition) -> Double {
        if category.isInvestmentCategory {
            return houseCreditPrincipalEUR
        }
        let lower = category.name.lowercased()
        if lower.contains("house") || lower.contains("home") || lower.contains("housing") {
            return houseCreditInterestEUR
        }
        return 0
    }

    private func categoryTotalEUR(_ category: CategoryDefinition) -> Double {
        let base = expenses
            .filter { $0.categoryId == category.id }
            .reduce(0) { $0 + $1.monthlyNormalizedAmountEUR }
        return base + syncedExtraEUR(for: category)
    }

    private var totalExpenseCategoriesEUR: Double {
        categories.reduce(0) { $0 + categoryTotalEUR($1) }
    }

    private var totalOutflowEUR: Double {
        totalExpenseCategoriesEUR + nonHouseCreditEMIsEUR
    }

    private var netCashflowEUR: Double {
        totalIncomeEUR - totalOutflowEUR
    }

    private var investmentTotalEUR: Double {
        categories
            .filter { $0.isInvestmentCategory }
            .reduce(0) { $0 + categoryTotalEUR($1) }
    }

    private var savingsRatePct: Double {
        totalIncomeEUR > 0 ? (investmentTotalEUR / totalIncomeEUR) * 100.0 : 0
    }

    // MARK: - Wealth & Debt Metrics
    private var totalGrossWealthEUR: Double {
        pillars.reduce(0) { $0 + $1.currentValueEUR }
    }

    private var totalDebtEUR: Double {
        loans.reduce(0) { $0 + $1.currentRemainingBalanceEUR }
    }

    private var netWorthEUR: Double {
        totalGrossWealthEUR - totalDebtEUR
    }

    private struct CashflowComparisonPoint: Identifiable {
        let id = UUID()
        let label: String
        let amountEUR: Double
        let color: Color
    }

    private var cashflowChartData: [CashflowComparisonPoint] {
        [
            CashflowComparisonPoint(label: "Monthly Inflow", amountEUR: totalIncomeEUR, color: .green),
            CashflowComparisonPoint(label: "Monthly Outflow", amountEUR: totalOutflowEUR, color: totalOutflowEUR > totalIncomeEUR ? .red : .indigo)
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // 1. Modern Net Worth & Gross Wealth Hero Card
                    heroWealthCard

                    // 2. Graphical Monthly Inflow vs. Outflow Comparison (Synced with Monthly Tab)
                    monthlyCashflowComparisonCard

                    // 3. Wealth Allocation Donut + Editable Wealth Positions (+ Add / Edit)
                    wealthAllocationCard

                    // 4. Monthly Outflow Mix (Synced with Monthly Tab Categories & Non-House EMIs)
                    monthlyOutflowMixCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(
                LinearGradient(
                    colors: [
                        Color(.systemGroupedBackground),
                        Color.indigo.opacity(0.05),
                        Color(.systemGroupedBackground)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            )
            .navigationTitle("Overview")
            .toolbar {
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
                    try? context.save()
                }
            }
        }
    }

    // MARK: - Subviews

    private var heroWealthCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TOTAL GROSS WEALTH")
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text(MoneyFormatter.format(totalGrossWealthEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("NET WORTH")
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text(MoneyFormatter.format(netWorthEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                        .font(.headline.bold())
                        .foregroundStyle(netWorthEUR >= 0 ? .green : .red)
                        .monospacedDigit()
                }
            }

            HStack(spacing: 10) {
                StatPill(
                    icon: "arrow.down.right.circle.fill",
                    label: "Total Debt",
                    value: MoneyFormatter.format(totalDebtEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0),
                    tint: .orange
                )
                StatPill(
                    icon: "chart.line.uptrend.xyaxis.circle.fill",
                    label: "Invested / mo",
                    value: MoneyFormatter.format(investmentTotalEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0),
                    tint: .green
                )
                StatPill(
                    icon: "sparkles",
                    label: "Savings Rate",
                    value: String(format: "%.1f%%", savingsRatePct),
                    tint: .indigo
                )
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [.indigo.opacity(0.35), .green.opacity(0.25), .clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.2
                        )
                )
        )
        .shadow(color: .black.opacity(0.06), radius: 12, x: 0, y: 6)
    }

    private var monthlyCashflowComparisonCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Monthly Inflow vs. Outflow")
                        .font(.headline.bold())
                    Text("Live-synced with Monthly tab")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                let isDeficit = totalOutflowEUR > totalIncomeEUR
                Text(isDeficit ? "Deficit" : "Surplus")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((isDeficit ? Color.red : Color.green).opacity(0.14), in: Capsule())
                    .foregroundStyle(isDeficit ? .red : .green)
            }

            // Graphical Bar Chart Comparison
            Chart(cashflowChartData) { item in
                BarMark(
                    x: .value("Type", item.label),
                    y: .value("Amount", item.amountEUR)
                )
                .foregroundStyle(item.color.gradient)
                .cornerRadius(10)
                .annotation(position: .top) {
                    Text(MoneyFormatter.format(item.amountEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                        .font(.caption.bold())
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                    AxisValueLabel {
                        if let raw = value.as(Double.self) {
                            Text(MoneyFormatter.format(raw, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                .font(.caption2)
                        }
                    }
                }
            }
            .frame(height: 195)

            Divider()

            HStack {
                Text("Inflow: \(MoneyFormatter.format(totalIncomeEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 2))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
                    .monospacedDigit()
                Spacer()
                Text("Outflow: \(MoneyFormatter.format(totalOutflowEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 2))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(totalOutflowEUR > totalIncomeEUR ? .red : .primary)
                    .monospacedDigit()
            }

            HStack {
                Text(totalOutflowEUR > totalIncomeEUR ? "Monthly Deficit" : "Monthly Net Balance")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(MoneyFormatter.format(netCashflowEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 2))
                    .font(.subheadline.bold())
                    .foregroundStyle(totalOutflowEUR > totalIncomeEUR ? .red : .green)
                    .monospacedDigit()
            }
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }

    private var wealthAllocationCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Wealth Allocation")
                        .font(.headline.bold())
                    Text("Investments, Pensions, Real Estate & Cash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showAddPillar = true
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.indigo.opacity(0.14), in: Capsule())
                        .foregroundStyle(.indigo)
                }
            }

            if pillars.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "building.columns")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("No wealth positions added yet")
                        .font(.subheadline.weight(.medium))
                    Text("Tap + Add to include your investment portfolio, pension position, house valuation, or cash.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            } else {
                Chart(pillars) { pillar in
                    SectorMark(
                        angle: .value("Value", max(0, pillar.currentValueEUR)),
                        innerRadius: .ratio(0.64),
                        angularInset: 2.5
                    )
                    .foregroundStyle(by: .value("Position", pillar.name))
                    .cornerRadius(6)
                }
                .chartLegend(position: .bottom, spacing: 10)
                .frame(height: 230)

                Divider()

                // Editable Wealth Positions List
                VStack(spacing: 10) {
                    ForEach(pillars) { pillar in
                        Button {
                            editingPillar = pillar
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pillar.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(pillar.category)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(MoneyFormatter.format(pillar.currentValueEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.primary)
                                        .monospacedDigit()
                                    if pillar.projected2030EUR > 0 {
                                        Text("2030 Est: \(MoneyFormatter.format(pillar.projected2030EUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                }
                                Image(systemName: "pencil")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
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
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }

    private var monthlyOutflowMixCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Monthly Outflow Mix")
                .font(.headline.bold())

            if nonHouseCreditEMIsEUR > 0 {
                let emiShare = totalOutflowEUR > 0 ? nonHouseCreditEMIsEUR / totalOutflowEUR : 0
                VStack(spacing: 5) {
                    HStack {
                        Label("Credits / Loan EMIs", systemImage: "creditcard.fill")
                            .font(.subheadline)
                            .foregroundStyle(.purple)
                        Spacer()
                        Text(MoneyFormatter.format(nonHouseCreditEMIsEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                        Text(String(format: "(%.1f%%)", emiShare * 100))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: min(1, max(0, emiShare)))
                        .tint(.purple)
                }
            }

            ForEach(categories) { cat in
                let catSum = categoryTotalEUR(cat)
                let share = totalOutflowEUR > 0 ? catSum / totalOutflowEUR : 0
                VStack(spacing: 5) {
                    HStack {
                        Label(cat.name, systemImage: cat.symbolName)
                            .font(.subheadline)
                            .foregroundStyle(cat.swiftUIColor)
                            .lineLimit(1)
                        Spacer()
                        Text(MoneyFormatter.format(catSum, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                        Text(String(format: "(%.1f%%)", share * 100))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: min(1, max(0, share)))
                        .tint(cat.swiftUIColor)
                }
            }
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

private struct StatPill: View {
    let icon: String
    let label: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(tint)
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.caption.bold())
                .monospacedDigit()
                .minimumScaleFactor(0.8)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
            _currentValueStr = State(initialValue: String(format: "%.0f", curDisp))
            _projected2030Str = State(initialValue: p.projected2030EUR > 0 ? String(format: "%.0f", projDisp) : "")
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
                        let cleanedCur = currentValueStr.replacingOccurrences(of: ",", with: ".")
                        let cleanedProj = projected2030Str.replacingOccurrences(of: ",", with: ".")
                        let trimmedName = name.trimmingCharacters(in: .whitespaces)
                        if let cur = Double(cleanedCur), !trimmedName.isEmpty {
                            let divisor = (currency == .eur || eurToInr <= 0) ? 1.0 : eurToInr
                            let proj = Double(cleanedProj) ?? 0
                            onSave(trimmedName, category, cur / divisor, proj / divisor)
                            dismiss()
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
