import SwiftUI
import SwiftData

struct ExpensesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.isSwipingLeft) private var isSwipingLeft
    @Environment(\.colorScheme) private var colorScheme
    private var glassTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 1)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }

    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]
    @Query(sort: \IncomeItem.title) private var allIncomes: [IncomeItem]
    @Query(sort: \CategoryDefinition.sortOrder) private var allCategories: [CategoryDefinition]
    @Query(sort: \ExpenseItem.title) private var allExpenses: [ExpenseItem]
    @Query(sort: \LoanItem.principalEUR, order: .reverse) private var allLoans: [LoanItem]

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String
    @Binding var activeProfileID: String

    @State private var showAddExpense = false
    @State private var showAddIncome = false
    @State private var showAddCategory = false
    @State private var editingExpense: ExpenseItem?
    @State private var editingIncome: IncomeItem?
    @State private var editingCategory: CategoryDefinition?
    @State private var categoryPendingDelete: CategoryDefinition?


    private var currentProfileId: UUID {
        LaunchDummySeedData.resolveActiveProfile(profiles: profiles, activeProfileID: activeProfileID)?.id ?? LaunchDummySeedData.unownedID
    }
    private var incomes: [IncomeItem] { allIncomes.filter { $0.profileId == currentProfileId } }
    private var categories: [CategoryDefinition] { allCategories.filter { $0.profileId == currentProfileId } }
    private var expenses: [ExpenseItem] { allExpenses.filter { $0.profileId == currentProfileId } }
    private var loans: [LoanItem] { allLoans.filter { $0.profileId == currentProfileId } }
    private var sampleItemCount: Int {
        incomes.filter { $0.isSampleData }.count + expenses.filter { $0.isSampleData }.count
    }

    private var currency: AppCurrency {
        AppCurrency(rawValue: currencyRaw) ?? .eur
    }

    private var totalInflowEUR: Double {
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

    private var totalExpenseEntriesEUR: Double {
        expenses.reduce(0) { $0 + $1.monthlyNormalizedAmountEUR }
    }

    private var totalOutflowEUR: Double {
        totalExpenseEntriesEUR + nonHouseCreditEMIsEUR + houseCreditInterestEUR + houseCreditPrincipalEUR
    }

    private var netCashflowEUR: Double {
        totalInflowEUR - totalOutflowEUR
    }

    private var isDeficit: Bool {
        totalOutflowEUR > totalInflowEUR
    }

    private func extraSyncedAmountEUR(for category: CategoryDefinition) -> Double {
        if category.id == CategoryDefinition.investmentSyncTarget(in: categories) {
            return houseCreditPrincipalEUR
        }
        if category.id == CategoryDefinition.houseSyncTarget(in: categories) {
            return houseCreditInterestEUR
        }
        return 0
    }

    private func deleteExpenseItem(_ item: ExpenseItem) {
        context.delete(item)
        try? context.save()
    }

    private func deleteCategorySafely(_ targetCat: CategoryDefinition) {
        let remainingCats = categories.filter { $0.id != targetCat.id }
        let fallbackCat = remainingCats.first(where: { !$0.isInvestmentCategory }) ?? remainingCats.first

        let linkedExpenses = expenses.filter { $0.categoryId == targetCat.id }
        for exp in linkedExpenses {
            if let fallback = fallbackCat {
                exp.categoryId = fallback.id
                exp.categoryNameSnapshot = fallback.name
            } else {
                context.delete(exp)
            }
        }
        context.delete(targetCat)
        try? context.save()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    SampleDataWarningBanner(sampleCount: sampleItemCount)

                    // 1. Modern Cashflow Summary Banner
                    cashflowSummaryCard

                    // 2. Quick-Add Popular Bills, Streaming & Utilities
                    quickAddStripCard

                    // 3. Auto-Synced Non-House Credits EMI Card
                    if !nonHouseCredits.isEmpty {
                        nonHouseCreditsCard
                    }

                    // 4. Monthly Inflows Card
                    inflowsCard

                    // 5. Outflow Categories Cards
                    ForEach(categories) { cat in
                        categoryCard(for: cat)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(glassTheme.ambientGlassGradient.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle("Monthly Budget")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ProfileToolbarButton(activeProfileID: $activeProfileID)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    CurrencyToggleButton(currencyRaw: $currencyRaw)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 8) {
                        ToolbarIconPill(
                            systemImage: "folder.badge.plus",
                            accessibilityLabel: "Add Category",
                            action: { showAddCategory = true }
                        )
                        ToolbarIconPill(
                            systemImage: "plus.circle.fill",
                            accessibilityLabel: "Add Expense",
                            action: { showAddExpense = true }
                        )
                    }
                }
            }
            .alert(
                "Remove Category?",
                isPresented: Binding(
                    get: { categoryPendingDelete != nil },
                    set: { if !$0 { categoryPendingDelete = nil } }
                ),
                presenting: categoryPendingDelete
            ) { cat in
                Button("Remove", role: .destructive) {
                    deleteCategorySafely(cat)
                    categoryPendingDelete = nil
                }
                Button("Cancel", role: .cancel) {
                    categoryPendingDelete = nil
                }
            } message: { cat in
                Text("Remove '\(cat.name)'? Any entries inside it will be moved to another category.")
            }
            .sheet(isPresented: $showAddExpense) {
                ExpenseEditorSheet(
                    modeTitle: "New Monthly Entry",
                    categories: categories,
                    currency: currency,
                    eurToInr: marketService.eurInrRate,
                    initialTitle: "",
                    initialAmountEUR: 0,
                    initialCategory: categories.first,
                    initialFrequency: .monthly,
                    initialNote: ""
                ) { title, amountEUR, selectedCat, frequency, note in
                    context.insert(
                        ExpenseItem(
                            profileId: currentProfileId,
                            isSampleData: false,
                            title: title,
                            categoryId: selectedCat.id,
                            categoryNameSnapshot: selectedCat.name,
                            monthlyAmountEUR: amountEUR,
                            isRecurring: frequency != .oneTime,
                            frequencyRaw: frequency.rawValue,
                            note: note
                        )
                    )
                    try? context.save()
                }
            }
            .sheet(item: $editingExpense) { item in
                let matchedCat = categories.first(where: { $0.id == item.categoryId }) ?? categories.first
                ExpenseEditorSheet(
                    modeTitle: "Edit Entry In-Place",
                    categories: categories,
                    currency: currency,
                    eurToInr: marketService.eurInrRate,
                    initialTitle: item.title,
                    initialAmountEUR: item.monthlyAmountEUR,
                    initialCategory: matchedCat,
                    initialFrequency: item.frequency,
                    initialNote: item.note
                ) { title, amountEUR, selectedCat, frequency, note in
                    item.title = title
                    item.monthlyAmountEUR = amountEUR
                    item.categoryId = selectedCat.id
                    item.categoryNameSnapshot = selectedCat.name
                    item.frequency = frequency
                    item.note = note
                    item.isSampleData = false
                    try? context.save()
                }
            }
            .sheet(isPresented: $showAddIncome) {
                IncomeEditorSheet(
                    modeTitle: "Add Monthly Inflow",
                    currency: currency,
                    eurToInr: marketService.eurInrRate,
                    initialTitle: "",
                    initialSource: "Salary",
                    initialAmountEUR: 0
                ) { title, source, amountEUR in
                    context.insert(IncomeItem(profileId: currentProfileId, isSampleData: false, title: title, sourceGroup: source, monthlyAmountEUR: amountEUR))
                    try? context.save()
                }
            }
            .sheet(item: $editingIncome) { item in
                IncomeEditorSheet(
                    modeTitle: "Edit Inflow In-Place",
                    currency: currency,
                    eurToInr: marketService.eurInrRate,
                    initialTitle: item.title,
                    initialSource: item.sourceGroup,
                    initialAmountEUR: item.monthlyAmountEUR
                ) { title, source, amountEUR in
                    item.title = title
                    item.sourceGroup = source
                    item.monthlyAmountEUR = amountEUR
                    item.isSampleData = false
                    try? context.save()
                }
            }
            .sheet(isPresented: $showAddCategory) {
                CategoryEditorSheet(
                    modeTitle: "New Category",
                    confirmLabel: "Create",
                    initialCategory: nil,
                    nextOrder: categories.count
                ) { name, sym, hex, isInvestment in
                    context.insert(
                        CategoryDefinition(
                            profileId: currentProfileId,
                            isSampleData: false,
                            name: name,
                            symbolName: sym,
                            colorHex: hex,
                            isInvestmentCategory: isInvestment,
                            sortOrder: categories.count
                        )
                    )
                    try? context.save()
                }
            }
            .sheet(item: $editingCategory) { cat in
                CategoryEditorSheet(
                    modeTitle: "Modify Category",
                    confirmLabel: "Save",
                    initialCategory: cat,
                    nextOrder: cat.sortOrder,
                    onDelete: categories.count > 1 ? {
                        deleteCategorySafely(cat)
                    } : nil
                ) { name, sym, hex, isInvestment in
                    cat.name = name
                    cat.symbolName = sym
                    cat.colorHex = hex
                    cat.isInvestmentCategory = isInvestment
                    for exp in expenses where exp.categoryId == cat.id {
                        exp.categoryNameSnapshot = name
                    }
                    try? context.save()
                }
            }
        }
    }

    // MARK: - Card Sections

    private var cashflowSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("MONTHLY INFLOW")
                        .font(.caption2.weight(.bold))
                        .tracking(0.6)
                        .foregroundStyle(glassTheme.heroSecondaryInk)
                    Text(MoneyFormatter.format(totalInflowEUR, currency: currency, eurToInr: marketService.eurInrRate))
                        .font(.title3.bold().rounded())
                        .foregroundStyle(SleekBluePalette.positiveGreen)
                        .monospacedDigit()
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("MONTHLY OUTFLOW")
                        .font(.caption2.weight(.bold))
                        .tracking(0.6)
                        .foregroundStyle(glassTheme.heroSecondaryInk)
                    Text(MoneyFormatter.format(totalOutflowEUR, currency: currency, eurToInr: marketService.eurInrRate))
                        .font(.title3.bold().rounded())
                        .foregroundStyle(isDeficit ? (Color(hex: "#DC2626") ?? .red) : glassTheme.heroPrimaryInk)
                        .monospacedDigit()
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                }
            }

            Divider().overlay(glassTheme.heroDividerColor)

            HStack {
                Text(isDeficit ? "Monthly Deficit" : "Monthly Net Balance")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(glassTheme.heroPrimaryInk)
                Spacer()
                Text(MoneyFormatter.format(netCashflowEUR, currency: currency, eurToInr: marketService.eurInrRate))
                    .font(.subheadline.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background((isDeficit ? SleekBluePalette.negativeRed : SleekBluePalette.positiveGreen).opacity(0.14), in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke((isDeficit ? SleekBluePalette.negativeRed : SleekBluePalette.positiveGreen).opacity(0.35), lineWidth: 1)
                    )
                    .foregroundStyle(isDeficit ? SleekBluePalette.negativeRed : SleekBluePalette.positiveGreen)
                    .monospacedDigit()
            }

            if isDeficit {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(glassTheme.mainColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Warning: Outflow Exceeds Inflow")
                            .font(.caption.bold())
                            .foregroundStyle(glassTheme.mainColor)
                        Text("Your monthly expenses, investments & credit EMIs exceed your monthly income by \(MoneyFormatter.format(abs(netCashflowEUR), currency: currency, eurToInr: marketService.eurInrRate)).")
                            .font(.caption2)
                            .foregroundStyle(glassTheme.heroSecondaryInk)
                    }
                }
                .padding(10)
                .glassInset(theme: glassTheme, cornerRadius: 12)
            }

            Label("Quarterly, half-yearly & yearly items normalized to monthly equivalents", systemImage: "calendar.badge.clock")
                .font(.caption2)
                .foregroundStyle(glassTheme.heroMutedInk)
        }
        .padding(18)
        .glassHero(theme: glassTheme, cornerRadius: 24)
    }

    private var quickAddStripCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Quick-Add Bills & Subscriptions", systemImage: "bolt.badge.plus")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                Spacer()
                Text("Tap to add")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(QuickBillPreset.presets) { preset in
                        Button {
                            let targetCat = categories.first { category in
                                preset.preferredCategoryKeyword.contains { kw in category.name.lowercased().contains(kw) }
                            } ?? categories.first(where: { !$0.isInvestmentCategory }) ?? categories.first
                            if let cat = targetCat {
                                context.insert(
                                    ExpenseItem(
                                        profileId: currentProfileId,
                                        isSampleData: false,
                                        title: preset.title,
                                        categoryId: cat.id,
                                        categoryNameSnapshot: cat.name,
                                        monthlyAmountEUR: preset.defaultAmountEUR,
                                        isRecurring: true,
                                        frequencyRaw: ExpenseFrequency.monthly.rawValue,
                                        note: preset.note
                                    )
                                )
                                try? context.save()
                            }
                        } label: {
                            HStack(spacing: 8) {
                                MerchantLogoBadge(
                                    title: preset.title,
                                    note: preset.note,
                                    fallbackSymbol: "plus.circle.fill",
                                    fallbackHex: "#6C9ADA",
                                    size: 28
                                )
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(preset.title)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                                        .lineLimit(1)
                                    Text(MoneyFormatter.format(preset.defaultAmountEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                        .font(.caption2)
                                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                                        .monospacedDigit()
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(
                                Capsule().stroke(AppTheme.slateBlue.opacity(0.35), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var nonHouseCreditsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Credits / Loan EMIs", systemImage: "creditcard.fill")
                    .font(.headline.bold())
                    .foregroundStyle(.purple)
                Spacer()
                Text(MoneyFormatter.format(nonHouseCreditEMIsEUR, currency: currency, eurToInr: marketService.eurInrRate))
                    .font(.subheadline.bold())
                    .foregroundStyle(.purple)
                    .monospacedDigit()
            }

            ForEach(nonHouseCredits) { loan in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(loan.name)
                            .font(.subheadline.weight(.semibold))
                        Text("\(loan.instituteName) • \(loan.purpose.shortLabel)")
                            .font(.caption)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    Spacer()
                    Text(MoneyFormatter.format(loan.activeMonthlyEMI_EUR, currency: currency, eurToInr: marketService.eurInrRate))
                        .font(.subheadline.bold())
                        .monospacedDigit()
                }
                .padding(10)
                .glassInset(theme: glassTheme, cornerRadius: 12)
            }
        }
        .padding(16)
        .glassPanel(theme: glassTheme, cornerRadius: 22)
    }

    private var inflowsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Monthly Inflow", systemImage: "arrow.down.left.circle.fill")
                    .font(.headline.bold())
                    .foregroundStyle(SleekBluePalette.positiveGreen)
                Spacer()
                Button {
                    showAddIncome = true
                } label: {
                    Label("Add Inflow", systemImage: "plus")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(SleekBluePalette.positiveGreen.opacity(0.14), in: Capsule())
                        .foregroundStyle(SleekBluePalette.positiveGreen)
                }
            }

            ForEach(incomes) { item in
                SwipeToDeleteContainer(entryTitle: item.title, cornerRadius: 14) {
                    context.delete(item); try? context.save()
                } content: {
                    Button {
                        if !isSwipingLeft {
                            editingIncome = item
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                                Text(item.sourceGroup)
                                    .font(.caption)
                                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                            }
                            Spacer()
                            Text(MoneyFormatter.format(item.monthlyAmountEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                .font(.subheadline.bold())
                                .foregroundStyle(SleekBluePalette.positiveGreen)
                                .monospacedDigit()
                            Image(systemName: "pencil")
                                .font(.caption)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                        .padding(12)
                        .glassInset(theme: glassTheme, cornerRadius: 14)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Edit Inflow") { editingIncome = item }
                        Button("Delete Inflow", role: .destructive) {
                            context.delete(item)
                            try? context.save()
                        }
                    }
                }
            }
        }
        .padding(16)
        .glassPanel(theme: glassTheme, cornerRadius: 22)
    }

    private func categoryCard(for cat: CategoryDefinition) -> some View {
        let catItems = expenses.filter { $0.categoryId == cat.id }
        let baseSum = catItems.reduce(0) { $0 + $1.monthlyNormalizedAmountEUR }
        let syncedExtra = extraSyncedAmountEUR(for: cat)
        let catSum = baseSum + syncedExtra

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(cat.swiftUIColor.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: cat.symbolName)
                        .font(.subheadline.bold())
                        .foregroundStyle(cat.swiftUIColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(cat.name)
                            .font(.subheadline.bold())
                            .lineLimit(1)
                        if cat.isInvestmentCategory {
                            Text("INVESTMENT")
                                .font(.system(size: 8, weight: .black))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(SleekBluePalette.positiveGreen.opacity(0.16), in: Capsule())
                                .foregroundStyle(SleekBluePalette.positiveGreen)
                        }
                    }
                    Text("\(catItems.count) item\(catItems.count == 1 ? "" : "s")")
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }

                Spacer()

                Text(MoneyFormatter.format(catSum, currency: currency, eurToInr: marketService.eurInrRate))
                    .font(.subheadline.bold())
                    .monospacedDigit()

                Button {
                    editingCategory = cat
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption.bold())
                        .padding(7)
                        .background(Color(.tertiarySystemFill), in: Circle())
                }
                .buttonStyle(.plain)

                if categories.count > 1 {
                    Button {
                        categoryPendingDelete = cat
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption.bold())
                            .foregroundStyle(SleekBluePalette.negativeRed)
                            .padding(7)
                            .background(SleekBluePalette.negativeRed.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }

            if cat.id == CategoryDefinition.investmentSyncTarget(in: categories) && houseCreditPrincipalEUR > 0 {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("House Credit Principal / Tilgung (Auto-Synced)")
                            .font(.caption.bold())
                            .foregroundStyle(SleekBluePalette.positiveGreen)
                        Text("Principal portion from House Credit → Monthly Investments")
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    Spacer()
                    Text(MoneyFormatter.format(houseCreditPrincipalEUR, currency: currency, eurToInr: marketService.eurInrRate))
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.positiveGreen)
                        .monospacedDigit()
                }
                .padding(10)
                .background(SleekBluePalette.positiveGreen.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            } else if syncedExtra > 0 {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("House Credit Interest Cost (Auto-Synced)")
                            .font(.caption.bold())
                            .foregroundStyle(.blue)
                        Text("Interest portion from House Credit → House Expenses")
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    Spacer()
                    Text(MoneyFormatter.format(syncedExtra, currency: currency, eurToInr: marketService.eurInrRate))
                        .font(.caption.bold())
                        .foregroundStyle(.blue)
                        .monospacedDigit()
                }
                .padding(10)
                .background(AppTheme.slateBlue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
            }

            ForEach(catItems) { item in
                ExpenseRowCard(
                    item: item,
                    category: cat,
                    currency: currency,
                    eurToInr: marketService.eurInrRate,
                    onEdit: { editingExpense = item },
                    onDelete: { deleteExpenseItem(item) }
                )
            }
        }
        .padding(16)
        .glassPanel(theme: glassTheme, cornerRadius: 22)
    }
}

private extension Font {
    func rounded() -> Font {
        self
    }
}

// MARK: - Expense Create / In-Place Edit Sheet
private struct ExpenseEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let modeTitle: String
    let categories: [CategoryDefinition]
    let currency: AppCurrency
    let eurToInr: Double

    @State private var title: String
    @State private var amountText: String
    @State private var selectedCategoryId: UUID
    @State private var frequency: ExpenseFrequency
    @State private var note: String

    let onSave: (String, Double, CategoryDefinition, ExpenseFrequency, String) -> Void

    init(
        modeTitle: String,
        categories: [CategoryDefinition],
        currency: AppCurrency,
        eurToInr: Double,
        initialTitle: String,
        initialAmountEUR: Double,
        initialCategory: CategoryDefinition?,
        initialFrequency: ExpenseFrequency,
        initialNote: String,
        onSave: @escaping (String, Double, CategoryDefinition, ExpenseFrequency, String) -> Void
    ) {
        self.modeTitle = modeTitle
        self.categories = categories
        self.currency = currency
        self.eurToInr = eurToInr
        _title = State(initialValue: initialTitle)
        let displayed = currency == .eur ? initialAmountEUR : initialAmountEUR * eurToInr
        _amountText = State(initialValue: displayed > 0 ? String(format: "%.2f", displayed) : "")
        _selectedCategoryId = State(initialValue: initialCategory?.id ?? categories.first?.id ?? UUID())
        _frequency = State(initialValue: initialFrequency)
        _note = State(initialValue: initialNote)
        self.onSave = onSave
    }

    private var currentCategory: CategoryDefinition? {
        categories.first(where: { $0.id == selectedCategoryId }) ?? categories.first
    }

    private var parsedEnteredEUR: Double {
        guard let parsed = AmountParser.parse(amountText) else { return 0 }
        return currency == .eur ? parsed : (eurToInr > 0 ? parsed / eurToInr : parsed)
    }

    private var previewMonthlyEUR: Double {
        frequency.monthlyAmount(from: parsedEnteredEUR)
    }

    private var amountFieldTitle: String {
        switch frequency {
        case .monthly: return "Monthly Amount (\(currency.symbol))"
        case .quarterly: return "Quarterly Amount — every 3 months (\(currency.symbol))"
        case .halfYearly: return "Half-Yearly Amount — every 6 months (\(currency.symbol))"
        case .yearly: return "Yearly Amount — once per year (\(currency.symbol))"
        case .oneTime: return "One-Time Amount (\(currency.symbol))"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (e.g., Car Insurance, ETF Plan)", text: $title)
                    Picker("Category", selection: $selectedCategoryId) {
                        ForEach(categories) { cat in
                            Label(cat.name, systemImage: cat.symbolName).tag(cat.id)
                        }
                    }
                    Picker("Billing Frequency", selection: $frequency) {
                        ForEach(ExpenseFrequency.allCases) { freq in
                            Text(freq.rawValue).tag(freq)
                        }
                    }
                    TextField(amountFieldTitle, text: $amountText)
                        .keyboardType(.decimalPad)
                    TextField("Optional Tag / Note", text: $note)
                } header: {
                    Text("Entry Details")
                } footer: {
                    Text(frequency.descriptionText)
                }

                Section("Monthly Analysis Impact") {
                    LabeledContent("Entered \(frequency.rawValue) Amount") {
                        Text(MoneyFormatter.format(parsedEnteredEUR, currency: currency, eurToInr: eurToInr))
                            .monospacedDigit()
                    }
                    LabeledContent("Counted in Monthly View (\(frequency.shortBadge))") {
                        Text(MoneyFormatter.format(previewMonthlyEUR, currency: currency, eurToInr: eurToInr))
                            .font(.headline.bold())
                            .foregroundStyle(SleekBluePalette.positiveGreen)
                            .monospacedDigit()
                    }
                }

                if currentCategory?.isInvestmentCategory == true {
                    Section("Top-Rated ETFs & Gold ETCs (Quick Select)") {
                        ForEach(InvestmentPresets.popularFunds) { preset in
                            Button {
                                title = preset.name
                                note = "\(preset.assetType) • \(preset.ticker)"
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(preset.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(SleekBluePalette.darkBlueInk)
                                        Text("\(preset.assetType) • \(preset.ticker)")
                                            .font(.caption)
                                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.left.circle")
                                        .foregroundStyle(SleekBluePalette.positiveGreen)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(modeTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let parsed = AmountParser.parse(amountText), !title.trimmingCharacters(in: .whitespaces).isEmpty, let cat = currentCategory {
                            let eurVal = currency == .eur ? parsed : (eurToInr > 0 ? parsed / eurToInr : parsed)
                            onSave(title.trimmingCharacters(in: .whitespaces), eurVal, cat, frequency, note)
                            dismiss()
                        }
                    }
                    .disabled(AmountParser.parse(amountText) == nil || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Income Create / In-Place Edit Sheet
private struct IncomeEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let modeTitle: String
    let currency: AppCurrency
    let eurToInr: Double

    @State private var title: String
    @State private var sourceGroup: String
    @State private var amountText: String

    let onSave: (String, String, Double) -> Void

    init(
        modeTitle: String,
        currency: AppCurrency,
        eurToInr: Double,
        initialTitle: String,
        initialSource: String,
        initialAmountEUR: Double,
        onSave: @escaping (String, String, Double) -> Void
    ) {
        self.modeTitle = modeTitle
        self.currency = currency
        self.eurToInr = eurToInr
        _title = State(initialValue: initialTitle)
        _sourceGroup = State(initialValue: initialSource)
        let displayed = currency == .eur ? initialAmountEUR : initialAmountEUR * eurToInr
        _amountText = State(initialValue: displayed > 0 ? String(format: "%.2f", displayed) : "")
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Income Title (e.g. Salary, Kindergeld)", text: $title)
                Picker("Type", selection: $sourceGroup) {
                    Text("Salary").tag("Salary")
                    Text("Govt. Subsidies / Kindergeld").tag("Govt. Subsidies / Kindergeld")
                    Text("Other Inflow").tag("Other Inflow")
                }
                TextField("Monthly Amount (\(currency.symbol))", text: $amountText)
                    .keyboardType(.decimalPad)
            }
            .navigationTitle(modeTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let parsed = AmountParser.parse(amountText), !title.trimmingCharacters(in: .whitespaces).isEmpty {
                            let eurVal = currency == .eur ? parsed : (eurToInr > 0 ? parsed / eurToInr : parsed)
                            onSave(title.trimmingCharacters(in: .whitespaces), sourceGroup, eurVal)
                            dismiss()
                        }
                    }
                    .disabled(AmountParser.parse(amountText) == nil || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Create / Modify Category Sheet
private struct CategoryEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let modeTitle: String
    let confirmLabel: String
    let nextOrder: Int
    let onDelete: (() -> Void)?
    let onSave: (String, String, String, Bool) -> Void

    @State private var name: String
    @State private var selectedSymbol: String
    @State private var selectedHex: String
    @State private var isInvestment: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    init(
        modeTitle: String,
        confirmLabel: String,
        initialCategory: CategoryDefinition?,
        nextOrder: Int,
        onDelete: (() -> Void)? = nil,
        onSave: @escaping (String, String, String, Bool) -> Void
    ) {
        self.modeTitle = modeTitle
        self.confirmLabel = confirmLabel
        self.nextOrder = nextOrder
        self.onDelete = onDelete
        self.onSave = onSave

        _name = State(initialValue: initialCategory?.name ?? "")
        _selectedSymbol = State(initialValue: initialCategory?.symbolName ?? "folder.fill")
        _selectedHex = State(initialValue: initialCategory?.colorHex ?? "#2563EB")
        _isInvestment = State(initialValue: initialCategory?.isInvestmentCategory ?? false)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g., Pet Care, Fitness, Childcare", text: $name)
                    Toggle("Investment / ETF / ETC Category", isOn: $isInvestment)
                } header: {
                    Text("Category Name")
                } footer: {
                    Text("Turn ON only for investment buckets (like ETFs/Gold). Investment categories automatically receive House Credit principal (Tilgung) and show ETF/Gold quick-select presets. Leave OFF for regular spending like Groceries.")
                }

                Section("Select Symbol") {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(SymbolCatalog.sfSymbols, id: \.self) { sym in
                            let isSelected = sym == selectedSymbol
                            Button {
                                selectedSymbol = sym
                            } label: {
                                let activeFill = Color(hex: selectedHex) ?? SleekBluePalette.darkBlueInk
                                Image(systemName: sym)
                                    .font(.title3.weight(isSelected ? .bold : .regular))
                                    .foregroundStyle(isSelected ? SleekBluePalette.softSkyTint : SleekBluePalette.darkBlueInk)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        isSelected ? activeFill : SleekBluePalette.softSkyTint,
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(isSelected ? activeFill : SleekBluePalette.borderBlue, lineWidth: isSelected ? 2 : 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("Accent Color") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(SymbolCatalog.colorHexes, id: \.self) { hex in
                                let isPicked = selectedHex.caseInsensitiveCompare(hex) == .orderedSame
                                Button {
                                    selectedHex = hex
                                } label: {
                                    Circle()
                                        .fill(Color(hex: hex) ?? .blue)
                                        .frame(width: 30, height: 30)
                                        .overlay(
                                            Circle()
                                                .stroke(.primary, lineWidth: isPicked ? 2.5 : 0)
                                                .padding(-2)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 6)
                    }

                    ColorPicker(
                        "More Colors",
                        selection: Binding<Color>(
                            get: { Color(hex: selectedHex) ?? .blue },
                            set: { newColor in
                                if let hex = newColor.toHexString() {
                                    selectedHex = hex
                                }
                            }
                        ),
                        supportsOpacity: false
                    )
                }

                if let onDelete {
                    Section {
                        Button(role: .destructive) {
                            onDelete()
                            dismiss()
                        } label: {
                            Label("Remove This Category", systemImage: "trash.fill")
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                }
            }
            .navigationTitle(modeTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(confirmLabel) {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        onSave(trimmed, selectedSymbol, selectedHex, isInvestment)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct QuickBillPreset: Identifiable {
    let id = UUID()
    let title: String
    let note: String
    let defaultAmountEUR: Double
    let preferredCategoryKeyword: [String]

    static let presets: [QuickBillPreset] = [
        .init(title: "Spotify", note: "Music Subscription", defaultAmountEUR: 11, preferredCategoryKeyword: ["sub", "entertain", "other"]),
        .init(title: "Netflix", note: "Streaming Subscription", defaultAmountEUR: 18, preferredCategoryKeyword: ["sub", "entertain", "other"]),
        .init(title: "Amazon Prime", note: "Prime & Delivery", defaultAmountEUR: 9, preferredCategoryKeyword: ["sub", "shop", "other"]),
        .init(title: "Amazon", note: "Shopping & Household", defaultAmountEUR: 75, preferredCategoryKeyword: ["other", "shop", "house"]),
        .init(title: "Telekom Mobile", note: "Telephone & Mobile", defaultAmountEUR: 45, preferredCategoryKeyword: ["sub", "house", "other"]),
        .init(title: "EnBW Electricity", note: "Strom & Power", defaultAmountEUR: 110, preferredCategoryKeyword: ["house", "util", "home"])
    ]
}


private struct ExpenseRowCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let item: ExpenseItem
    let category: CategoryDefinition
    let currency: AppCurrency
    let eurToInr: Double
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var rowTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 1)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }

    private var formattedMonthly: String {
        MoneyFormatter.format(item.monthlyNormalizedAmountEUR, currency: currency, eurToInr: eurToInr)
    }

    private var formattedBilled: String {
        MoneyFormatter.format(item.monthlyAmountEUR, currency: currency, eurToInr: eurToInr)
    }

    var body: some View {
        SwipeToDeleteContainer(entryTitle: item.title, cornerRadius: 14) {
            onDelete()
        } content: {
            HStack(alignment: .center, spacing: 10) {
                Button {
                    onEdit()
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        MerchantLogoBadge(
                            title: item.title,
                            note: item.note,
                            fallbackSymbol: category.symbolName,
                            fallbackHex: category.colorHex,
                            size: 28
                        )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(SleekBluePalette.darkBlueInk)
                                .lineLimit(1)
                            if item.frequency != .monthly || !item.note.isEmpty {
                                HStack(spacing: 6) {
                                    if item.frequency != .monthly {
                                        Text(item.frequency.shortBadge)
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(rowTheme.mainColor.opacity(0.18), in: Capsule())
                                            .foregroundStyle(rowTheme.mainColor)
                                        Text("Billed: \(formattedBilled)")
                                            .font(.caption2)
                                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                                            .monospacedDigit()
                                    }
                                    if !item.note.isEmpty {
                                        Text(item.note)
                                            .font(.caption2)
                                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(formattedMonthly)
                                .font(.subheadline.bold())
                                .foregroundStyle(SleekBluePalette.darkBlueInk)
                                .monospacedDigit()
                        }
                        Image(systemName: "pencil")
                            .font(.caption)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                }
                .buttonStyle(.plain)


            }
            .padding(11)
            .glassInset(theme: rowTheme, cornerRadius: 14)
            .contextMenu {
                Button("Edit Item") { onEdit() }
                Button("Delete Item", role: .destructive) { onDelete() }
            }
        }
    }
}
