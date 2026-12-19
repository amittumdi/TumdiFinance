import SwiftUI
import SwiftData

struct ExpensesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \IncomeItem.title) private var incomes: [IncomeItem]
    @Query(sort: \CategoryDefinition.sortOrder) private var categories: [CategoryDefinition]
    @Query(sort: \ExpenseItem.title) private var expenses: [ExpenseItem]
    @Query(sort: \LoanItem.principalEUR, order: .reverse) private var loans: [LoanItem]

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String

    @State private var showAddExpense = false
    @State private var showAddIncome = false
    @State private var showAddCategory = false
    @State private var editingExpense: ExpenseItem?
    @State private var editingIncome: IncomeItem?
    @State private var editingCategory: CategoryDefinition?
    @State private var categoryPendingDelete: CategoryDefinition?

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
        if category.isInvestmentCategory {
            return houseCreditPrincipalEUR
        }
        let lower = category.name.lowercased()
        if lower.contains("house") || lower.contains("home") || lower.contains("housing") {
            return houseCreditInterestEUR
        }
        return 0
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
            List {
                // 1. Monthly Inflow vs. Outflow Tally & Deficit Warning
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Monthly Inflow")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(MoneyFormatter.format(totalInflowEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                    .font(.headline.bold())
                                    .foregroundStyle(.green)
                                    .monospacedDigit()
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text("Monthly Outflow (incl. EMIs)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(MoneyFormatter.format(totalOutflowEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                    .font(.headline.bold())
                                    .foregroundStyle(isDeficit ? .red : .primary)
                                    .monospacedDigit()
                            }
                        }

                        Divider()

                        HStack {
                            Text(isDeficit ? "Monthly Deficit" : "Monthly Net Balance")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(MoneyFormatter.format(netCashflowEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                .font(.subheadline.bold())
                                .foregroundStyle(isDeficit ? .red : .green)
                                .monospacedDigit()
                        }

                        if isDeficit {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.red)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Warning: Outflow Exceeds Inflow")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.red)
                                    Text("Your monthly expenses, investments & credit EMIs exceed your monthly income by \(MoneyFormatter.format(abs(netCashflowEUR), currency: currency, eurToInr: marketService.eurInrRate)). Adjust amounts in-place to balance your budget.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(10)
                            .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                        }

                        Label("Quarterly, half-yearly & yearly items are normalized to monthly equivalents", systemImage: "calendar.badge.clock")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                // 2. Non-House Credits EMI Section
                if !nonHouseCredits.isEmpty {
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Credits EMIs (Excl. House Credit)")
                                    .font(.subheadline.weight(.semibold))
                                Text("\(nonHouseCredits.count) non-house credit\(nonHouseCredits.count == 1 ? "" : "s") synced from Credits tab")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(MoneyFormatter.format(nonHouseCreditEMIsEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                .font(.subheadline.bold())
                                .foregroundStyle(.purple)
                                .monospacedDigit()
                        }

                        ForEach(nonHouseCredits) { loan in
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(loan.name)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("\(loan.instituteName) • \(loan.purpose.shortLabel)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(MoneyFormatter.format(loan.monthlyEMI_EUR, currency: currency, eurToInr: marketService.eurInrRate))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .padding(.vertical, 2)
                        }
                    } header: {
                        HStack {
                            Label("Credits / Loan EMIs (Auto-Synced)", systemImage: "creditcard.fill")
                                .foregroundStyle(.purple)
                            Spacer()
                            Text(MoneyFormatter.format(nonHouseCreditEMIsEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                .font(.caption.bold())
                                .monospacedDigit()
                        }
                    }
                }

                // 3. Editable Monthly Inflows
                Section {
                    ForEach(incomes) { item in
                        Button {
                            editingIncome = item
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .foregroundStyle(.primary)
                                    Text(item.sourceGroup)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(MoneyFormatter.format(item.monthlyAmountEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.green)
                                    .monospacedDigit()
                                Image(systemName: "pencil")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            context.delete(incomes[index])
                        }
                        try? context.save()
                    }
                } header: {
                    HStack {
                        Text("Monthly Inflow (Salaries & Subsidies)")
                        Spacer()
                        Button("Add Inflow") { showAddIncome = true }
                            .font(.caption.bold())
                    }
                }

                // 4. Editable Outflow Categories
                ForEach(categories) { cat in
                    let catItems = expenses.filter { $0.categoryId == cat.id }
                    let baseSum = catItems.reduce(0) { $0 + $1.monthlyNormalizedAmountEUR }
                    let syncedExtra = extraSyncedAmountEUR(for: cat)
                    let catSum = baseSum + syncedExtra

                    Section {
                        if cat.isInvestmentCategory && houseCreditPrincipalEUR > 0 {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("House Credit Principal / Tilgung (Auto-Synced)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.green)
                                    Text("Principal portion from House Credit → Monthly Investments")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(MoneyFormatter.format(houseCreditPrincipalEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                    .font(.caption.bold())
                                    .foregroundStyle(.green)
                                    .monospacedDigit()
                            }
                        } else if syncedExtra > 0 {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("House Credit Interest Cost (Auto-Synced)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.blue)
                                    Text("Interest portion from House Credit → House Expenses")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(MoneyFormatter.format(syncedExtra, currency: currency, eurToInr: marketService.eurInrRate))
                                    .font(.caption.bold())
                                    .foregroundStyle(.blue)
                                    .monospacedDigit()
                            }
                        }

                        ForEach(catItems) { item in
                            Button {
                                editingExpense = item
                            } label: {
                                HStack(alignment: .top, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.title)
                                            .foregroundStyle(.primary)
                                        HStack(spacing: 6) {
                                            Text("\(item.frequency.rawValue) (\(item.frequency.shortBadge))")
                                                .font(.caption2.weight(.semibold))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                                                .foregroundStyle(Color.accentColor)
                                            if item.frequency != .monthly {
                                                Text("Billed: \(MoneyFormatter.format(item.monthlyAmountEUR, currency: currency, eurToInr: marketService.eurInrRate))")
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .monospacedDigit()
                                            }
                                            if !item.note.isEmpty {
                                                Text("• \(item.note)")
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(MoneyFormatter.format(item.monthlyNormalizedAmountEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                            .font(.subheadline.weight(.semibold))
                                            .monospacedDigit()
                                        Text("/ mo")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Image(systemName: "pencil")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.top, 2)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                context.delete(catItems[index])
                            }
                            try? context.save()
                        }
                    } header: {
                        HStack(spacing: 8) {
                            Label(cat.name, systemImage: cat.symbolName)
                                .foregroundStyle(cat.swiftUIColor)
                            if cat.isInvestmentCategory {
                                Text("INVESTMENT")
                                    .font(.system(size: 9, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.green.opacity(0.15), in: Capsule())
                                    .foregroundStyle(.green)
                            }
                            Spacer()
                            Text(MoneyFormatter.format(catSum, currency: currency, eurToInr: marketService.eurInrRate))
                                .font(.caption.bold())
                                .monospacedDigit()
                            Button {
                                editingCategory = cat
                            } label: {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Modify \(cat.name)")

                            if categories.count > 1 {
                                Button(role: .destructive) {
                                    categoryPendingDelete = cat
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove \(cat.name)")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Monthly Budget")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    CurrencyToggleButton(currencyRaw: $currencyRaw)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            showAddCategory = true
                        } label: {
                            Image(systemName: "folder.badge.plus")
                        }
                        .accessibilityLabel("Add Category")

                        Button {
                            showAddExpense = true
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                        .accessibilityLabel("Add Expense")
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
                    context.insert(IncomeItem(title: title, sourceGroup: source, monthlyAmountEUR: amountEUR))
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
        let cleaned = amountText.replacingOccurrences(of: ",", with: ".")
        guard let parsed = Double(cleaned), parsed.isFinite, parsed >= 0 else { return 0 }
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
                            .foregroundStyle(.green)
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
                                            .foregroundStyle(.primary)
                                        Text("\(preset.assetType) • \(preset.ticker)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.left.circle")
                                        .foregroundStyle(.green)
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
                        let cleaned = amountText.replacingOccurrences(of: ",", with: ".")
                        if let parsed = Double(cleaned), !title.trimmingCharacters(in: .whitespaces).isEmpty, let cat = currentCategory {
                            let eurVal = currency == .eur ? parsed : (eurToInr > 0 ? parsed / eurToInr : parsed)
                            onSave(title.trimmingCharacters(in: .whitespaces), eurVal, cat, frequency, note)
                            dismiss()
                        }
                    }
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
                        let cleaned = amountText.replacingOccurrences(of: ",", with: ".")
                        if let parsed = Double(cleaned), !title.trimmingCharacters(in: .whitespaces).isEmpty {
                            let eurVal = currency == .eur ? parsed : (eurToInr > 0 ? parsed / eurToInr : parsed)
                            onSave(title.trimmingCharacters(in: .whitespaces), sourceGroup, eurVal)
                            dismiss()
                        }
                    }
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
                                Image(systemName: sym)
                                    .font(.title3)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        isSelected ? (Color(hex: selectedHex) ?? .blue).opacity(0.2) : Color(.secondarySystemFill),
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(isSelected ? (Color(hex: selectedHex) ?? .blue) : .clear, lineWidth: 2)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("Accent Color") {
                    HStack(spacing: 12) {
                        ForEach(SymbolCatalog.colorHexes, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex) ?? .blue)
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Circle().stroke(.primary, lineWidth: selectedHex == hex ? 2.5 : 0)
                                )
                                .onTapGesture { selectedHex = hex }
                        }
                    }
                    .padding(.vertical, 4)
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
