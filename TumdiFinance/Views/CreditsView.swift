import SwiftUI
import SwiftData
import Charts

struct CreditsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var colorScheme
    private var glassTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 2)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }

    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]
    @Query(sort: \LoanItem.principalEUR, order: .reverse) private var allLoans: [LoanItem]

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String
    @Binding var activeProfileID: String

    @State private var showAddLoan = false
    @State private var editingLoan: LoanItem?


    private var currentProfileId: UUID {
        LaunchDummySeedData.resolveActiveProfile(profiles: profiles, activeProfileID: activeProfileID)?.id ?? LaunchDummySeedData.unownedID
    }
    private var loans: [LoanItem] { allLoans.filter { $0.profileId == currentProfileId } }
    private var sampleLoanCount: Int { loans.filter { $0.isSampleData }.count }

    private var currency: AppCurrency { AppCurrency(rawValue: currencyRaw) ?? .eur }
    private var totalMonthlyEMI_EUR: Double { loans.reduce(0) { $0 + $1.monthlyEMI_EUR } }
    private var totalRemainingEUR: Double { loans.reduce(0) { $0 + $1.currentRemainingBalanceEUR } }
    private var totalHouseInterestEUR: Double { loans.reduce(0) { $0 + $1.houseExpenseAllocationEUR } }
    private var totalHousePrincipalEUR: Double { loans.reduce(0) { $0 + $1.investmentAllocationEUR } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    SampleDataWarningBanner(sampleCount: sampleLoanCount)

                    // 1. Modern Dark Credit Summary Card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("COMBINED MONTHLY EMI")
                                    .font(.caption2.weight(.bold))
                                    .tracking(0.8)
                                    .foregroundStyle(glassTheme.heroSecondaryInk)
                                Text(MoneyFormatter.format(totalMonthlyEMI_EUR, currency: currency, eurToInr: marketService.eurInrRate))
                                    .font(.system(size: 30, weight: .bold, design: .rounded))
                                    .foregroundStyle(glassTheme.heroPrimaryInk)
                                    .monospacedDigit()
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text("TOTAL REMAINING DEBT")
                                    .font(.caption2.weight(.bold))
                                    .tracking(0.7)
                                    .foregroundStyle(glassTheme.heroSecondaryInk)
                                Text(MoneyFormatter.format(totalRemainingEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                    .font(.headline.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(AppTheme.warmAmber.opacity(0.22), in: Capsule())
                                    .foregroundStyle(AppTheme.warmAmber)
                                    .monospacedDigit()
                            }
                        }

                        if totalHouseInterestEUR > 0 || totalHousePrincipalEUR > 0 {
                            Divider().overlay(glassTheme.heroDividerColor)
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("House Interest → House Exp.")
                                        .font(.caption2)
                                        .foregroundStyle(glassTheme.heroSecondaryInk)
                                    Text(MoneyFormatter.format(totalHouseInterestEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                        .font(.caption.bold())
                                        .foregroundStyle(AppTheme.slateBlue)
                                        .monospacedDigit()
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("House Principal → Investment")
                                        .font(.caption2)
                                        .foregroundStyle(glassTheme.heroSecondaryInk)
                                    Text(MoneyFormatter.format(totalHousePrincipalEUR, currency: currency, eurToInr: marketService.eurInrRate))
                                        .font(.caption.bold())
                                        .foregroundStyle(Color(hex: "#34D399") ?? .green)
                                        .monospacedDigit()
                                }
                            }
                        }

                        Label("EMIs & House credit interest/principal split auto-sync into Monthly Budget", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(glassTheme.heroMutedInk)
                    }
                    .padding(18)
                    .glassHero(theme: glassTheme, cornerRadius: 24)
                    .shadow(color: .black.opacity(0.16), radius: 12, x: 0, y: 6)

                    // 2. Loan Cards
                    ForEach(loans) { loan in
                        SwipeToDeleteContainer(entryTitle: loan.name, cornerRadius: 22) {
                            context.delete(loan)
                            try? context.save()
                        } content: {
                            CreditCardView(
                                loan: loan,
                                currency: currency,
                                eurToInr: marketService.eurInrRate,
                                glassTheme: glassTheme,
                                onEdit: { editingLoan = loan },
                                onDelete: {
                                    context.delete(loan)
                                    try? context.save()
                                }
                            )
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(glassTheme.ambientGlassGradient.ignoresSafeArea())
            .navigationTitle("Credits (\(loans.count))")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ProfileToolbarButton(activeProfileID: $activeProfileID)
                }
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
                            profileId: currentProfileId,
                            isSampleData: false,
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
                    initialLoan: loan,
                    onDelete: {
                        context.delete(loan)
                        try? context.save()
                        editingLoan = nil
                    }
                ) { name, institute, purpose, principalEUR, rate, emiEUR, startDate, durationMonths, isFullyAmortizing, fixedYears in
                    loan.name = name
                    loan.isSampleData = false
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


private struct CreditCardView: View {
    @Environment(\.isSwipingLeft) private var isSwipingLeft
    let loan: LoanItem
    let currency: AppCurrency
    let eurToInr: Double
    let glassTheme: GlassThemeEngine
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var interestText: String {
        MoneyFormatter.format(loan.currentMonthlyInterestEUR, currency: currency, eurToInr: eurToInr)
    }

    private var principalText: String {
        MoneyFormatter.format(loan.currentMonthlyPrincipalEUR, currency: currency, eurToInr: eurToInr)
    }

    private var creditAmountText: String {
        MoneyFormatter.format(loan.principalEUR, currency: currency, eurToInr: eurToInr, decimals: 0)
    }

    private var emiText: String {
        MoneyFormatter.format(loan.monthlyEMI_EUR, currency: currency, eurToInr: eurToInr, decimals: 2)
    }

    private var balloonText: String {
        MoneyFormatter.format(loan.balloonBalanceAtFixedEndEUR, currency: currency, eurToInr: eurToInr, decimals: 0)
    }

    private var targetDateText: String {
        let dt = loan.isFullyAmortizing ? loan.endDate : loan.fixedRateEndDate
        return dt.formatted(.dateTime.month(.abbreviated).year())
    }

    var body: some View {
        Button {
            if !isSwipingLeft {
                onEdit()
            }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                headerRow
                badgesRow
                if loan.isHouseCredit {
                    houseSplitBox
                }
                metricsRow
                if !loan.isFullyAmortizing {
                    balloonRow
                }
                amortizationChart
            }
            .padding(16)
            .glassPanel(theme: glassTheme, cornerRadius: 22)
            .shadow(color: .black.opacity(0.18), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Edit Credit", action: onEdit)
            Button("Delete Credit", role: .destructive, action: onDelete)
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(loan.name)
                    .font(.headline.bold())
                    .foregroundStyle(.primary)
                Label(loan.instituteName, systemImage: "building.columns.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Text(String(format: "%.3f%% p.a.", loan.annualInterestRate * 100))
                    .font(.caption.bold())
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(AppTheme.slateBlue.opacity(0.16), in: Capsule())
                    .foregroundStyle(AppTheme.slateBlue)
                Label("Edit", systemImage: "pencil")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var badgesRow: some View {
        let statusColor: Color = loan.isFullyAmortizing ? .green : AppTheme.warmAmber
        return HStack(spacing: 6) {
            Label(loan.purpose.shortLabel, systemImage: loan.isHouseCredit ? "house.fill" : "creditcard.fill")
                .font(.caption2.weight(.bold))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background((loan.isHouseCredit ? AppTheme.slateBlue : Color.purple).opacity(0.16), in: Capsule())
                .foregroundStyle(loan.isHouseCredit ? AppTheme.slateBlue : .purple)

            HStack(spacing: 4) {
                Image(systemName: loan.isFullyAmortizing ? "checkmark.seal.fill" : "lock.fill")
                    .font(.caption2)
                Text(loan.repaymentTypeBadge)
                    .font(.caption2.weight(.bold))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(statusColor.opacity(0.16), in: Capsule())
            .foregroundStyle(statusColor)
        }
    }

    private var houseSplitBox: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Interest (House Expense)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(interestText)
                    .font(.caption.bold())
                    .foregroundStyle(AppTheme.slateBlue)
                    .monospacedDigit()
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("Principal / Tilgung (Investment)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(principalText)
                    .font(.caption.bold())
                    .foregroundStyle(.green)
                    .monospacedDigit()
            }
        }
        .padding(10)
        .glassInset(theme: glassTheme, cornerRadius: 12)
    }

    private var metricsRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Credit Amount")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(creditAmountText)
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
                    .monospacedDigit()
            }
            Spacer()
            VStack(alignment: .center, spacing: 2) {
                Text("EMI / mo")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(emiText)
                    .font(.subheadline.bold())
                    .foregroundStyle(AppTheme.slateBlue)
                    .monospacedDigit()
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(loan.isFullyAmortizing ? "Payoff Date" : "Rate Fixed Until")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(targetDateText)
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
            }
        }
    }

    private var balloonRow: some View {
        HStack {
            Text("Est. Remaining at Fixed End:")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
            Text(balloonText)
                .font(.caption.bold())
                .foregroundStyle(AppTheme.warmAmber)
                .monospacedDigit()
        }
    }

    private var amortizationChart: some View {
        let lineColor: Color = loan.isFullyAmortizing ? .green : AppTheme.warmAmber
        return Chart(loan.amortizationSchedule) { row in
            LineMark(
                x: .value("Date", row.date),
                y: .value("Balance", row.remainingBalance)
            )
            .foregroundStyle(lineColor.gradient)
            .interpolationMethod(.catmullRom)
        }
        .frame(height: 110)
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

    let onDelete: (() -> Void)?
    let onSave: (String, String, CreditPurpose, Double, Double, Double, Date, Int, Bool, Int) -> Void

    init(
        modeTitle: String,
        currency: AppCurrency,
        eurToInr: Double,
        initialLoan: LoanItem?,
        onDelete: (() -> Void)? = nil,
        onSave: @escaping (String, String, CreditPurpose, Double, Double, Double, Date, Int, Bool, Int) -> Void
    ) {
        self.modeTitle = modeTitle
        self.currency = currency
        self.eurToInr = eurToInr
        self.onDelete = onDelete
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

                if let onDelete {
                    Section {
                        Button(role: .destructive) {
                            onDelete()
                            dismiss()
                        } label: {
                            Label("Delete Credit", systemImage: "trash")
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
