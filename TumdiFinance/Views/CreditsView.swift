import SwiftUI
import SwiftData
import Charts

struct CreditsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \LoanItem.principalEUR, order: .reverse) private var loans: [LoanItem]

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String

    @State private var showAddLoan = false
    @State private var editingLoan: LoanItem?

    private var currency: AppCurrency { AppCurrency(rawValue: currencyRaw) ?? .eur }
    private var totalMonthlyEMI_EUR: Double { loans.reduce(0) { $0 + $1.monthlyEMI_EUR } }
    private var totalRemainingEUR: Double { loans.reduce(0) { $0 + $1.currentRemainingBalanceEUR } }
    private var totalHouseInterestEUR: Double { loans.reduce(0) { $0 + $1.houseExpenseAllocationEUR } }
    private var totalHousePrincipalEUR: Double { loans.reduce(0) { $0 + $1.investmentAllocationEUR } }

    var body: some View {
        NavigationStack {
            List {
                // Combined Credit Summary Card
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Combined Monthly EMI")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(MoneyFormatter.format(totalMonthlyEMI_EUR, currency: currency, eurToInr: marketService.eurInrRate))
                                    .font(.title2.bold())
                                    .foregroundStyle(.purple)
                                    .monospacedDigit()
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("Total Remaining Debt")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(MoneyFormatter.format(totalRemainingEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                    .font(.headline.bold())
                                    .monospacedDigit()
                            }
                        }

                        if totalHouseInterestEUR > 0 || totalHousePrincipalEUR > 0 {
                            Divider()
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("House Interest → House Exp.")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text(MoneyFormatter.format(totalHouseInterestEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                        .font(.caption.bold())
                                        .foregroundStyle(.blue)
                                        .monospacedDigit()
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("House Principal → Investment")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text(MoneyFormatter.format(totalHousePrincipalEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                        .font(.caption.bold())
                                        .foregroundStyle(.green)
                                        .monospacedDigit()
                                }
                            }
                        }

                        Label("EMIs & House credit interest/principal split auto-sync into Monthly Budget", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                // Editable Loan Cards
                ForEach(loans) { loan in
                    Section {
                        Button {
                            editingLoan = loan
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(loan.name)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                        Label(loan.instituteName, systemImage: "building.columns.fill")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 4) {
                                        Text(String(format: "%.3f%% p.a.", loan.annualInterestRate * 100))
                                            .font(.caption.bold())
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Color.blue.opacity(0.15), in: Capsule())
                                            .foregroundStyle(.blue)
                                        Label("Edit", systemImage: "pencil")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                // Purpose & Repayment Structure Badges
                                HStack(spacing: 6) {
                                    Label(loan.purpose.shortLabel, systemImage: loan.isHouseCredit ? "house.fill" : "creditcard.fill")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background((loan.isHouseCredit ? Color.blue : Color.purple).opacity(0.15), in: Capsule())
                                        .foregroundStyle(loan.isHouseCredit ? .blue : .purple)

                                    HStack(spacing: 4) {
                                        Image(systemName: loan.isFullyAmortizing ? "checkmark.seal.fill" : "lock.fill")
                                            .font(.caption2)
                                        Text(loan.repaymentTypeBadge)
                                            .font(.caption2.weight(.semibold))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        (loan.isFullyAmortizing ? Color.green : Color.orange).opacity(0.15),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(loan.isFullyAmortizing ? .green : .orange)
                                }

                                if loan.isHouseCredit {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Interest (House Expense)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                            Text(MoneyFormatter.format(loan.currentMonthlyInterestEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                                .font(.caption.bold())
                                                .foregroundStyle(.blue)
                                                .monospacedDigit()
                                        }
                                        Spacer()
                                        VStack(alignment: .trailing, spacing: 2) {
                                            Text("Principal / Tilgung (Investment)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                            Text(MoneyFormatter.format(loan.currentMonthlyPrincipalEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                                .font(.caption.bold())
                                                .foregroundStyle(.green)
                                                .monospacedDigit()
                                        }
                                    }
                                    .padding(8)
                                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                                }

                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Credit Amount")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        Text(MoneyFormatter.format(loan.principalEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .monospacedDigit()
                                    }
                                    Spacer()
                                    VStack(alignment: .center, spacing: 2) {
                                        Text("EMI / mo")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        Text(MoneyFormatter.format(loan.monthlyEMI_EUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 2))
                                            .font(.subheadline.bold())
                                            .foregroundStyle(.purple)
                                            .monospacedDigit()
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(loan.isFullyAmortizing ? "Payoff Date" : "Rate Fixed Until")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        Text((loan.isFullyAmortizing ? loan.endDate : loan.fixedRateEndDate).formatted(.dateTime.month(.abbreviated).year()))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                    }
                                }

                                if !loan.isFullyAmortizing {
                                    HStack {
                                        Text("Est. Remaining at Fixed End:")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Text(MoneyFormatter.format(loan.balloonBalanceAtFixedEndEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                            .font(.caption.bold())
                                            .foregroundStyle(.orange)
                                            .monospacedDigit()
                                    }
                                }

                                Chart(loan.amortizationSchedule) { row in
                                    LineMark(
                                        x: .value("Date", row.date),
                                        y: .value("Balance", row.remainingBalance)
                                    )
                                    .foregroundStyle(loan.isFullyAmortizing ? .green : .purple)
                                    .interpolationMethod(.catmullRom)
                                }
                                .frame(height: 100)
                                .padding(.top, 2)
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .onDelete { offsets in
                    for i in offsets {
                        context.delete(loans[i])
                    }
                    try? context.save()
                }
            }
            .navigationTitle("Credits (\(loans.count))")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    CurrencyToggleButton(currencyRaw: $currencyRaw)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAddLoan = true } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                }
            }
            .sheet(isPresented: $showAddLoan) {
                LoanEditorSheet(
                    modeTitle: "Add New Credit",
                    currency: currency,
                    eurToInr: marketService.eurInrRate,
                    initialLoan: nil
                ) { name, institute, purpose, principalEUR, rate, emiEUR, startDate, durationMonths, isFullyAmortizing, fixedYears in
                    context.insert(
                        LoanItem(
                            name: name,
                            instituteName: institute,
                            purposeRaw: purpose.rawValue,
                            principalEUR: principalEUR,
                            annualInterestRate: rate,
                            monthlyEMI_EUR: emiEUR,
                            startDate: startDate,
                            durationMonths: durationMonths,
                            isFullyAmortizing: isFullyAmortizing,
                            fixedInterestYears: fixedYears
                        )
                    )
                    try? context.save()
                }
            }
            .sheet(item: $editingLoan) { loan in
                LoanEditorSheet(
                    modeTitle: "Edit Credit In-Place",
                    currency: currency,
                    eurToInr: marketService.eurInrRate,
                    initialLoan: loan
                ) { name, institute, purpose, principalEUR, rate, emiEUR, startDate, durationMonths, isFullyAmortizing, fixedYears in
                    loan.name = name
                    loan.instituteName = institute
                    loan.purpose = purpose
                    loan.principalEUR = principalEUR
                    loan.annualInterestRate = rate
                    loan.monthlyEMI_EUR = emiEUR
                    loan.startDate = startDate
                    loan.durationMonths = durationMonths
                    loan.isFullyAmortizing = isFullyAmortizing
                    loan.fixedInterestYears = fixedYears
                    try? context.save()
                }
            }
        }
    }
}

// MARK: - Create / In-Place Edit Credit Sheet
private struct LoanEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let modeTitle: String
    let currency: AppCurrency
    let eurToInr: Double

    @State private var name: String
    @State private var selectedInstitute: String
    @State private var customInstitute: String
    @State private var purpose: CreditPurpose
    @State private var principalStr: String
    @State private var ratePctStr: String
    @State private var emiStr: String
    @State private var startDate: Date
    @State private var durationMonthsStr: String
    @State private var isFullyAmortizing: Bool
    @State private var fixedInterestYears: Int

    let onSave: (String, String, CreditPurpose, Double, Double, Double, Date, Int, Bool, Int) -> Void

    init(
        modeTitle: String,
        currency: AppCurrency,
        eurToInr: Double,
        initialLoan: LoanItem?,
        onSave: @escaping (String, String, CreditPurpose, Double, Double, Double, Date, Int, Bool, Int) -> Void
    ) {
        self.modeTitle = modeTitle
        self.currency = currency
        self.eurToInr = eurToInr
        self.onSave = onSave

        if let loan = initialLoan {
            _name = State(initialValue: loan.name)
            if GermanCreditInstitutes.presets.contains(loan.instituteName) && loan.instituteName != "Other (Enter Manually)" {
                _selectedInstitute = State(initialValue: loan.instituteName)
                _customInstitute = State(initialValue: "")
            } else {
                _selectedInstitute = State(initialValue: "Other (Enter Manually)")
                _customInstitute = State(initialValue: loan.instituteName)
            }
            _purpose = State(initialValue: loan.purpose)
            let pDisplay = currency == .eur ? loan.principalEUR : loan.principalEUR * eurToInr
            let eDisplay = currency == .eur ? loan.monthlyEMI_EUR : loan.monthlyEMI_EUR * eurToInr
            _principalStr = State(initialValue: String(format: "%.2f", pDisplay))
            _ratePctStr = State(initialValue: String(format: "%.3f", loan.annualInterestRate * 100.0))
            _emiStr = State(initialValue: String(format: "%.2f", eDisplay))
            _startDate = State(initialValue: loan.startDate)
            _durationMonthsStr = State(initialValue: String(loan.durationMonths))
            _isFullyAmortizing = State(initialValue: loan.isFullyAmortizing)
            _fixedInterestYears = State(initialValue: loan.fixedInterestYears)
        } else {
            _name = State(initialValue: "")
            _selectedInstitute = State(initialValue: GermanCreditInstitutes.presets.first ?? "Sparkasse")
            _customInstitute = State(initialValue: "")
            _purpose = State(initialValue: .standardCredit)
            _principalStr = State(initialValue: "")
            _ratePctStr = State(initialValue: "")
            _emiStr = State(initialValue: "")
            _startDate = State(initialValue: .now)
            _durationMonthsStr = State(initialValue: "120")
            _isFullyAmortizing = State(initialValue: true)
            _fixedInterestYears = State(initialValue: 10)
        }
    }

    private var resolvedInstitute: String {
        if selectedInstitute == "Other (Enter Manually)" {
            let trimmed = customInstitute.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty ? "Other Bank" : trimmed
        }
        return selectedInstitute
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Credit & Institute") {
                    TextField("Credit Name (e.g., Home Mortgage, Car Loan)", text: $name)
                    Picker("Credit Type", selection: $purpose) {
                        ForEach(CreditPurpose.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    Picker("German Credit Institute", selection: $selectedInstitute) {
                        ForEach(GermanCreditInstitutes.presets, id: \.self) { bank in
                            Text(bank).tag(bank)
                        }
                    }
                    if selectedInstitute == "Other (Enter Manually)" {
                        TextField("Enter Bank / Institute Name", text: $customInstitute)
                    }
                }

                if purpose == .houseCredit {
                    Section("House Credit Monthly Budget Split") {
                        Text("Interest portion is mapped to House Expenses (rent/interest cost), and Principal / Tilgung portion is mapped to Investment (equity building) in Monthly Budget.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Loan Terms (\(currency.symbol))") {
                    TextField("Amount of Credit (\(currency.symbol))", text: $principalStr)
                        .keyboardType(.decimalPad)
                    TextField("Monthly EMI (\(currency.symbol))", text: $emiStr)
                        .keyboardType(.decimalPad)
                    TextField("Annual Interest Rate % (e.g., 3.75)", text: $ratePctStr)
                        .keyboardType(.decimalPad)
                    DatePicker("Start Date", selection: $startDate, displayedComponents: .date)
                }

                Section("Repayment Structure") {
                    Toggle("Fully Amortizing (Volltilger)", isOn: $isFullyAmortizing)

                    if isFullyAmortizing {
                        TextField("Total Duration (Months)", text: $durationMonthsStr)
                            .keyboardType(.numberPad)
                        Text("Loan is paid off completely to €0 by the end of the duration.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Fixed Interest Period", selection: $fixedInterestYears) {
                            ForEach(GermanCreditInstitutes.fixedRateOptions, id: \.self) { yrs in
                                Text("\(yrs) Years").tag(yrs)
                            }
                        }
                        Text("Interest rate is locked for \(fixedInterestYears) years; any remaining balance (Restschuld) is refinanced or paid off after that period.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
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
                        let pRaw = Double(principalStr.replacingOccurrences(of: ",", with: "."))
                        let rRaw = Double(ratePctStr.replacingOccurrences(of: ",", with: "."))
                        let emiRaw = Double(emiStr.replacingOccurrences(of: ",", with: "."))
                        let trimmedName = name.trimmingCharacters(in: .whitespaces)

                        if let p = pRaw, let r = rRaw, let emi = emiRaw, !trimmedName.isEmpty {
                            let divisor = (currency == .eur || eurToInr <= 0) ? 1.0 : eurToInr
                            let months = isFullyAmortizing ? max(Int(durationMonthsStr) ?? 120, 1) : (fixedInterestYears * 12)
                            onSave(
                                trimmedName,
                                resolvedInstitute,
                                purpose,
                                p / divisor,
                                r / 100.0,
                                emi / divisor,
                                startDate,
                                months,
                                isFullyAmortizing,
                                fixedInterestYears
                            )
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}
