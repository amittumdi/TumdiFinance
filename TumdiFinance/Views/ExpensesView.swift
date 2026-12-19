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

    // Sheets & Edit Targets
    @State private var showAddExpense = false
    @State private var showAddIncome = false
    @State private var showAddCategory = false
    @State private var editingExpense: ExpenseItem?
    @State private var editingIncome: IncomeItem?

    private var currency: AppCurrency {
        AppCurrency(rawValue: currencyRaw) ?? .eur
    }

    private var totalInflowEUR: Double {
        incomes.reduce(0) { $0 + $1.monthlyAmountEUR }
    }

    // Standard (non-house) credit EMIs
    private var standardCreditEMIsEUR: Double {
        loans.reduce(0) { $0 + $1.standardEMIAllocationEUR }
    }

    // House credit interest -> House Expenses; House credit principal -> Investment
    private var houseCreditInterestEUR: Double {
        loans.reduce(0) { $0 + $1.houseExpenseAllocationEUR }
    }

    private var houseCreditPrincipalEUR: Double {
        loans.reduce(0) { $0 + $1.investmentAllocationEUR }
    }

    // Combined EMI across all credits (displayed in summary & synced section)
    private var combinedCreditEMIsEUR: Double {
        loans.reduce(0) { $0 + $1.monthlyEMI_EUR }
    }

    private var totalExpenseEntriesEUR: Double {
        expenses.reduce(0) { $0 + $1.monthlyAmountEUR }
    }

    private var totalOutflowEUR: Double {
        totalExpenseEntriesEUR + combinedCreditEMIsEUR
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

                        Label("Stored strictly on-device • Zero external sharing", systemImage: "lock.shield.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                // 2. Auto-Synced Combined Credit EMIs (from Credits Tab)
                if !loans.isEmpty {
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Combined Credit EMIs")
                                    .font(.subheadline.weight(.semibold))
                                Text("\(loans.count) active credit\(loans.count == 1 ? "" : "s") synced from Credits tab")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(MoneyFormatter.format(combinedCreditEMIsEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                .font(.subheadline.bold())
                                .foregroundStyle(.purple)
                                .monospacedDigit()
                        }

                        ForEach(loans) { loan in
                            VStack(alignment: .leading, spacing: 3) {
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
                                if loan.isHouseCredit {
                                    Text("Interest \(MoneyFormatter.format(loan.currentMonthlyInterestEUR, currency: currency, eurToInr: marketService.eurInrRate)) → House Expenses • Principal \(MoneyFormatter.format(loan.currentMonthlyPrincipalEUR, currency: currency, eurToInr: marketService.eurInrRate)) → Investment")
                                        .font(.caption2)
                                        .foregroundStyle(.blue)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    } header: {
                        HStack {
                            Label("Credits / Loan EMIs (Auto-Synced)", systemImage: "creditcard.fill")
                                .foregroundStyle(.purple)
                            Spacer()
                            Text(MoneyFormatter.format(combinedCreditEMIsEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                .font(.caption.bold())
                                .monospacedDigit()
                        }
                    }
                }

                // 3. Editable Monthly Inflows (Salaries, Kindergeld, Subsidies)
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

                // 4. Editable Outflow Categories (Including House Credit Interest -> House & Principal -> Investment)
                ForEach(categories) { cat in
                    let catItems = expenses.filter { $0.categoryId == cat.id }
                    let baseSum = catItems.reduce(0) { $0 + $1.monthlyAmountEUR }
                    let syncedExtra = extraSyncedAmountEUR(for: cat)
                    let catSum = baseSum + syncedExtra

                    Section {
                        if cat.isInvestmentCategory && houseCreditPrincipalEUR > 0 {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("House Credit Principal / Tilgung (Auto-Synced)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.green)
                                    Text("Equity principal portion from House Credit")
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
                                    Text("House Credit Interest / Rent Cost (Auto-Synced)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.blue)
                                    Text("Interest portion from House Credit")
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
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .foregroundStyle(.primary)
                                        if !item.note.isEmpty {
                                            Text(item.note)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text(MoneyFormatter.format(item.monthlyAmountEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                        .font(.subheadline.weight(.semibold))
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
                                context.delete(catItems[index])
                            }
                            try? context.save()
                        }
                    } header: {
                        HStack {
                            Label(cat.name, systemImage: cat.symbolName)
                                .foregroundStyle(cat.swiftUIColor)
                            Spacer()
                            Text(MoneyFormatter.format(catSum, currency: currency, eurToInr: marketService.eurInrRate))
                                .font(.caption.bold())
                                .monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle("Monthly Budget")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 8) {
                        CurrencyToggleButton(currencyRaw: $currencyRaw)
                        Button {
                            showAddCategory = true
                        } label: {
                            Label("Category", systemImage: "folder.badge.plus")
                                .font(.caption.bold())
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddExpense = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                }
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
                    initialRecurring: true,
                    initialNote: ""
                ) { title, amountEUR, selectedCat, recurring, note in
                    context.insert(
                        ExpenseItem(
                            title: title,
                            categoryId: selectedCat.id,
                            categoryNameSnapshot: selectedCat.name,
                            monthlyAmountEUR: amountEUR,
                            isRecurring: recurring,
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
                    initialRecurring: item.isRecurring,
                    initialNote: item.note
                ) { title, amountEUR, selectedCat, recurring, note in
                    item.title = title
                    item.monthlyAmountEUR = amountEUR
                    item.categoryId = selectedCat.id
                    item.categoryNameSnapshot = selectedCat.name
                    item.isRecurring = recurring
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
                AddCategorySheet(nextOrder: categories.count) { newCat in
                    context.insert(newCat)
                    try? context.save()
                }
            }
        }
    }
}

// MARK: - Expense Create / In-Place Edit Sheet (Includes Top ETF & Gold ETC Picker)
private struct ExpenseEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let modeTitle: String
    let categories: [CategoryDefinition]
    let currency: AppCurrency
    let eurToInr: Double

    @State private var title: String
    @State private var amountText: String
    @State private var selectedCategoryId: UUID
    @State private var isRecurring: Bool
    @State private var note: String

    let onSave: (String, Double, CategoryDefinition, Bool, String) -> Void

    init(
        modeTitle: String,
        categories: [CategoryDefinition],
        currency: AppCurrency,
        eurToInr: Double,
        initialTitle: String,
        initialAmountEUR: Double,
        initialCategory: CategoryDefinition?,
        initialRecurring: Bool,
        initialNote: String,
        onSave: @escaping (String, Double, CategoryDefinition, Bool, String) -> Void
    ) {
        self.modeTitle = modeTitle
        self.categories = categories
        self.currency = currency
        self.eurToInr = eurToInr
        _title = State(initialValue: initialTitle)
        let displayed = currency == .eur ? initialAmountEUR : initialAmountEUR * eurToInr
        _amountText = State(initialValue: displayed > 0 ? String(format: "%.2f", displayed) : "")
        _selectedCategoryId = State(initialValue: initialCategory?.id ?? categories.first?.id ?? UUID())
        _isRecurring = State(initialValue: initialRecurring)
        _note = State(initialValue: initialNote)
        self.onSave = onSave
    }

    private var currentCategory: CategoryDefinition? {
        categories.first(where: { $0.id == selectedCategoryId }) ?? categories.first
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Entry Details") {
                    TextField("Name (e.g., Electricity, ETF Plan)", text: $title)
                    TextField("Monthly Amount (\(currency.symbol))", text: $amountText)
                        .keyboardType(.decimalPad)
                    Picker("Category", selection: $selectedCategoryId) {
                        ForEach(categories) { cat in
                            Label(cat.name, systemImage: cat.symbolName).tag(cat.id)
                        }
                    }
                    Toggle("Recurring Monthly", isOn: $isRecurring)
                    TextField("Optional Tag / Note", text: $note)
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
                            onSave(title.trimmingCharacters(in: .whitespaces), eurVal, cat, isRecurring, note)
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

// MARK: - Create Custom Category with SF Symbol Picker
private struct AddCategorySheet: View {
    @Environment(\.dismiss) private var dismiss
    let nextOrder: Int

    @State private var name = ""
    @State private var selectedSymbol = "folder.fill"
    @State private var selectedHex = "#2563EB"
    @State private var isInvestment = false

    let onCreate: (CategoryDefinition) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    var body: some View {
        NavigationStack {
            Form {
                Section("Category Name") {
                    TextField("e.g., Pet Care, Fitness, Childcare", text: $name)
                    Toggle("Investment / ETF / ETC Category", isOn: $isInvestment)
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
            }
            .navigationTitle("New Category")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        let trimmed = name.trimmingCharacters(in: .whitespaces)
                        if !trimmed.isEmpty {
                            onCreate(
                                CategoryDefinition(
                                    name: trimmed,
                                    symbolName: selectedSymbol,
                                    colorHex: selectedHex,
                                    isInvestmentCategory: isInvestment,
                                    sortOrder: nextOrder
                                )
                            )
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}
