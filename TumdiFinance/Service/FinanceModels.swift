import Foundation
import SwiftData
import SwiftUI

// MARK: - Currency Preference
enum AppCurrency: String, CaseIterable, Identifiable {
    case eur = "EUR"
    case inr = "INR"

    var id: String { rawValue }
    var symbol: String { self == .eur ? "€" : "₹" }
}

struct MoneyFormatter {
    private static var cache: [String: NumberFormatter] = [:]

    static func format(_ eurAmount: Double, currency: AppCurrency, eurToInr: Double = 98.50, decimals: Int = 2) -> String {
        let value = currency == .eur ? eurAmount : eurAmount * eurToInr
        let key = "\(currency.rawValue)_\(decimals)"
        let formatter: NumberFormatter
        if let existing = cache[key] {
            formatter = existing
        } else {
            let f = NumberFormatter()
            f.numberStyle = .currency
            f.currencyCode = currency.rawValue
            f.currencySymbol = currency.symbol
            f.maximumFractionDigits = decimals
            f.minimumFractionDigits = decimals
            f.locale = Locale(identifier: currency == .eur ? "de_DE" : "en_IN")
            cache[key] = f
            formatter = f
        }
        return formatter.string(from: NSNumber(value: value)) ?? "\(currency.symbol)\(String(format: "%.\(decimals)f", value))"
    }
}

// MARK: - Expense Billing / Occurrence Frequency
enum ExpenseFrequency: String, CaseIterable, Identifiable, Codable {
    case monthly = "Monthly"
    case quarterly = "Quarterly"
    case halfYearly = "Half-Yearly"
    case yearly = "Yearly"
    case oneTime = "One-Time"

    var id: String { rawValue }

    var shortBadge: String {
        switch self {
        case .monthly: return "M"
        case .quarterly: return "Q"
        case .halfYearly: return "HY"
        case .yearly: return "Y"
        case .oneTime: return "OT"
        }
    }

    var descriptionText: String {
        switch self {
        case .monthly: return "1:1 — full entered amount is counted in Monthly analysis."
        case .quarterly: return "÷3 — entered amount is divided by 3 for Monthly analysis."
        case .halfYearly: return "÷6 — entered amount is divided by 6 for Monthly analysis."
        case .yearly: return "÷12 — entered amount is divided by 12 for Monthly analysis."
        case .oneTime: return "One-time entry — counted 1:1 in the current Monthly view."
        }
    }

    func monthlyAmount(from enteredAmountEUR: Double) -> Double {
        switch self {
        case .monthly, .oneTime:
            return enteredAmountEUR
        case .quarterly:
            return enteredAmountEUR / 3.0
        case .halfYearly:
            return enteredAmountEUR / 6.0
        case .yearly:
            return enteredAmountEUR / 12.0
        }
    }
}

// MARK: - Curated Symbol Picker Options
enum SymbolCatalog {
    static let sfSymbols: [String] = [
        "folder.fill", "creditcard.fill", "cart.fill", "house.fill", "bolt.fill",
        "car.fill", "airplane", "shield.checkered", "repeat.circle.fill",
        "chart.line.uptrend.xyaxis", "sparkles", "gift.fill", "heart.fill",
        "dumbbell.fill", "gamecontroller.fill", "book.fill", "bag.fill", "wrench.and.screwdriver.fill", "music.note", "play.tv.fill", "phone.fill", "wifi", "drop.fill", "flame.fill", "shippingbox.fill"
    ]

    static let colorHexes: [String] = [
        "#2563EB", "#1D4ED8", "#0284C7", "#0891B2", "#0D9488", "#059669",
        "#16A34A", "#65A30D", "#CA8A04", "#D97706", "#EA580C", "#DC2626",
        "#E11D48", "#DB2777", "#C026D3", "#9333EA", "#7C3AED", "#4F46E5",
        "#3B82F6", "#14B8A6", "#84CC16", "#F59E0B", "#F97316", "#64748B"
    ]
}

// MARK: - Top-Rated ETFs & Gold ETCs Presets
struct AssetPreset: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let ticker: String
    let assetType: String // "ETF" or "Gold ETC"
}

enum InvestmentPresets {
    static let popularFunds: [AssetPreset] = [
        AssetPreset(name: "iShares Core MSCI World UCITS ETF", ticker: "IWDA / EUNL", assetType: "ETF"),
        AssetPreset(name: "Vanguard FTSE All-World UCITS ETF", ticker: "VWCE", assetType: "ETF"),
        AssetPreset(name: "Invesco EQQQ Nasdaq-100 UCITS ETF", ticker: "EQQQ", assetType: "ETF"),
        AssetPreset(name: "Xtrackers MSCI India Swap UCITS ETF", ticker: "XCS6", assetType: "ETF"),
        AssetPreset(name: "iShares Core S&P 500 UCITS ETF", ticker: "CSPX / SXR8", assetType: "ETF"),
        AssetPreset(name: "Xetra-Gold ETC", ticker: "4GLD", assetType: "Gold ETC"),
        AssetPreset(name: "EUWAX Gold II ETC", ticker: "EWG2", assetType: "Gold ETC")
    ]
}

// MARK: - German Credit Institutes Catalog
enum GermanCreditInstitutes {
    static let presets: [String] = [
        "Sparkasse",
        "Volksbank / Raiffeisenbank",
        "ING-DiBa",
        "Deutsche Bank",
        "Commerzbank",
        "DKB (Deutsche Kreditbank)",
        "Postbank",
        "HypoVereinsbank (UniCredit)",
        "Santander Consumer Bank",
        "Targobank",
        "Consors Finanz",
        "KfW (Kreditanstalt für Wiederaufbau)",
        "Interhyp",
        "Dr. Klein",
        "Allianz Baufinanzierung",
        "Schwäbisch Hall",
        "Wüstenrot",
        "VW Bank / Audi Bank",
        "BMW Bank",
        "Mercedes-Benz Bank",
        "Other (Enter Manually)"
    ]

    static let fixedRateOptions: [Int] = [5, 10, 15, 20, 25, 30]
}

// MARK: - Credit Purpose Types
enum CreditPurpose: String, CaseIterable, Identifiable {
    case houseCredit = "House Credit (Baufinanzierung)"
    case standardCredit = "General / Car / Other Credit"

    var id: String { rawValue }
    var shortLabel: String {
        self == .houseCredit ? "House Credit" : "Standard Credit"
    }
}

// MARK: - SwiftData Models (100% Local On-Device, cloudKitDatabase: .none)

@Model
final class CategoryDefinition {
    @Attribute(.unique) var id: UUID
    var profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var isSampleData: Bool = false
    var name: String
    var symbolName: String
    var colorHex: String
    var isInvestmentCategory: Bool
    var sortOrder: Int

    init(
        id: UUID = UUID(),
        profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        isSampleData: Bool = false,
        name: String,
        symbolName: String,
        colorHex: String = "#2563EB",
        isInvestmentCategory: Bool = false,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.profileId = profileId
        self.isSampleData = isSampleData
        self.name = name
        self.symbolName = symbolName
        self.colorHex = colorHex
        self.isInvestmentCategory = isInvestmentCategory
        self.sortOrder = sortOrder
    }

    var swiftUIColor: Color {
        Color(hex: colorHex) ?? .blue
    }
}

@Model
final class IncomeItem {
    @Attribute(.unique) var id: UUID
    var profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var isSampleData: Bool = false
    var title: String
    var sourceGroup: String // "Salary", "Govt. Subsidies / Kindergeld", "Other Inflow"
    var monthlyAmountEUR: Double

    init(
        id: UUID = UUID(),
        profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        isSampleData: Bool = false,
        title: String,
        sourceGroup: String = "Salary",
        monthlyAmountEUR: Double
    ) {
        self.id = id
        self.profileId = profileId
        self.isSampleData = isSampleData
        self.title = title
        self.sourceGroup = sourceGroup
        self.monthlyAmountEUR = monthlyAmountEUR
    }
}

@Model
final class ExpenseItem {
    @Attribute(.unique) var id: UUID
    var profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var isSampleData: Bool = false
    var title: String
    var categoryId: UUID
    var categoryNameSnapshot: String
    /// Raw entered amount for the selected frequency (e.g., yearly insurance premium or monthly ETF amount)
    var monthlyAmountEUR: Double
    var isRecurring: Bool
    var frequencyRaw: String = ExpenseFrequency.monthly.rawValue
    var note: String

    init(
        id: UUID = UUID(),
        profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        isSampleData: Bool = false,
        title: String,
        categoryId: UUID,
        categoryNameSnapshot: String,
        monthlyAmountEUR: Double,
        isRecurring: Bool = true,
        frequencyRaw: String = ExpenseFrequency.monthly.rawValue,
        note: String = ""
    ) {
        self.id = id
        self.profileId = profileId
        self.isSampleData = isSampleData
        self.title = title
        self.categoryId = categoryId
        self.categoryNameSnapshot = categoryNameSnapshot
        self.monthlyAmountEUR = monthlyAmountEUR
        self.isRecurring = isRecurring
        self.frequencyRaw = frequencyRaw
        self.note = note
    }

    var frequency: ExpenseFrequency {
        get { ExpenseFrequency(rawValue: frequencyRaw) ?? (isRecurring ? .monthly : .oneTime) }
        set {
            frequencyRaw = newValue.rawValue
            isRecurring = (newValue != .oneTime)
        }
    }

    /// Normalized monthly equivalent shown in Monthly Budget & Overview analysis
    var monthlyNormalizedAmountEUR: Double {
        frequency.monthlyAmount(from: monthlyAmountEUR)
    }
}

// MARK: - Multi-Loan & Wealth Allocation Models (100% Local On-Device)

struct AmortizationRow: Identifiable {
    let id = UUID()
    let monthIndex: Int
    let date: Date
    let payment: Double
    let interest: Double
    let tilgung: Double
    let remainingBalance: Double
}

@Model
final class LoanItem {
    @Attribute(.unique) var id: UUID
    var profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var isSampleData: Bool = false
    var name: String
    var instituteName: String
    var purposeRaw: String // CreditPurpose.rawValue
    var principalEUR: Double
    var annualInterestRate: Double
    var monthlyEMI_EUR: Double
    var startDate: Date
    var durationMonths: Int
    var isFullyAmortizing: Bool // Volltilger (Fully Amortizing) vs. Fixed-Rate Period (Zinsbindung)
    var fixedInterestYears: Int // Used when isFullyAmortizing == false (e.g., 5, 10, 15, 20)
    var annualSondertilgungEUR: Double = 0.0 // Optional annual special principal repayment (Sondertilgung)
    var postFixedRefinanceRate: Double = 0.035 // Hypothetical interest rate after Zinsbindung ends

    init(
        id: UUID = UUID(),
        profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        isSampleData: Bool = false,
        name: String,
        instituteName: String = "Sparkasse",
        purposeRaw: String = CreditPurpose.standardCredit.rawValue,
        principalEUR: Double,
        annualInterestRate: Double,
        monthlyEMI_EUR: Double,
        startDate: Date,
        durationMonths: Int,
        isFullyAmortizing: Bool = true,
        fixedInterestYears: Int = 10,
        annualSondertilgungEUR: Double = 0.0,
        postFixedRefinanceRate: Double = 0.035
    ) {
        self.id = id
        self.profileId = profileId
        self.isSampleData = isSampleData
        self.name = name
        self.instituteName = instituteName
        self.purposeRaw = purposeRaw
        self.principalEUR = principalEUR
        self.annualInterestRate = annualInterestRate
        self.monthlyEMI_EUR = monthlyEMI_EUR
        self.startDate = startDate
        self.durationMonths = durationMonths
        self.isFullyAmortizing = isFullyAmortizing
        self.fixedInterestYears = fixedInterestYears
        self.annualSondertilgungEUR = annualSondertilgungEUR
        self.postFixedRefinanceRate = postFixedRefinanceRate
    }

    var purpose: CreditPurpose {
        get { CreditPurpose(rawValue: purposeRaw) ?? .standardCredit }
        set { purposeRaw = newValue.rawValue }
    }

    var isHouseCredit: Bool {
        purpose == .houseCredit
    }

    /// Current monthly interest portion (Zinsanteil) for the active month
    var currentMonthlyInterestEUR: Double {
        let monthlyRate = annualInterestRate / 12.0
        return min(monthlyEMI_EUR, currentRemainingBalanceEUR * monthlyRate)
    }

    /// Current monthly principal / amortization portion (Tilgungsanteil)
    var currentMonthlyPrincipalEUR: Double {
        max(0, monthlyEMI_EUR - currentMonthlyInterestEUR)
    }

    /// For House Credits: Interest counts as House Expense (rent/interest cost); Principal counts as Monthly Investment (equity buildup)
    var houseExpenseAllocationEUR: Double {
        isHouseCredit ? currentMonthlyInterestEUR : 0
    }

    var investmentAllocationEUR: Double {
        isHouseCredit ? currentMonthlyPrincipalEUR : 0
    }

    /// For Non-House Credits: Full EMI counts toward Credits EMI in Monthly Budget
    var standardEMIAllocationEUR: Double {
        isHouseCredit ? 0 : monthlyEMI_EUR
    }

    var endDate: Date {
        Calendar.current.date(byAdding: .month, value: durationMonths, to: startDate) ?? startDate
    }

    var fixedRateEndDate: Date {
        Calendar.current.date(byAdding: .year, value: max(fixedInterestYears, 1), to: startDate) ?? endDate
    }

    var repaymentTypeBadge: String {
        isFullyAmortizing ? "Fully Amortizing (Volltilger)" : "Fixed Rate • \(fixedInterestYears) yrs"
    }

    private static var scheduleCache: [String: [AmortizationRow]] = [:]

    private var scheduleCacheKey: String {
        "\(principalEUR)|\(annualInterestRate)|\(monthlyEMI_EUR)|\(startDate.timeIntervalSinceReferenceDate)|\(durationMonths)|\(isFullyAmortizing)|\(fixedInterestYears)|\(annualSondertilgungEUR)|\(postFixedRefinanceRate)"
    }

    private func buildAmortizationSchedule() -> [AmortizationRow] {
    var rows: [AmortizationRow] = []
    var balance = principalEUR
    let monthlyRate = annualInterestRate / 12.0
    let totalMonths = isFullyAmortizing ? max(durationMonths, 1) : max(fixedInterestYears * 12, 1)

    for m in 1...totalMonths {
        guard balance > 0.01 else { break }
        let interest = balance * monthlyRate
        var principalPaid = min(balance, max(monthlyEMI_EUR - interest, 0))
        if annualSondertilgungEUR > 0 && m % 12 == 0 {
            let extra = min(max(0, balance - principalPaid), annualSondertilgungEUR)
            principalPaid += extra
        }
        balance = max(0, balance - principalPaid)
        let date = Calendar.current.date(byAdding: .month, value: m, to: startDate) ?? startDate
        rows.append(
            AmortizationRow(
                monthIndex: m,
                date: date,
                payment: principalPaid + interest,
                interest: interest,
                tilgung: principalPaid,
                remainingBalance: balance
            )
        )
    }
    return rows
    }

    var amortizationSchedule: [AmortizationRow] {
        let key = scheduleCacheKey
        if let cached = Self.scheduleCache[key] {
            return cached
        }
        let computed = buildAmortizationSchedule()
        if Self.scheduleCache.count > 128 {
            Self.scheduleCache.removeAll(keepingCapacity: true)
        }
        Self.scheduleCache[key] = computed
        return computed
    }

    /// Remaining debt at the end of the fixed-rate period (Restschuld)
    var balloonBalanceAtFixedEndEUR: Double {
        if isFullyAmortizing { return 0 }
        return amortizationSchedule.last?.remainingBalance ?? principalEUR
    }

    var totalInterestEUR: Double {
        amortizationSchedule.reduce(0) { $0 + $1.interest }
    }

    var currentRemainingBalanceEUR: Double {
        let monthsElapsed = max(0, Calendar.current.dateComponents([.month], from: startDate, to: .now).month ?? 0)
        if monthsElapsed == 0 { return principalEUR }
        let schedule = amortizationSchedule
        if monthsElapsed >= schedule.count {
            return isFullyAmortizing ? 0 : (schedule.last?.remainingBalance ?? 0)
        }
        return schedule[monthsElapsed - 1].remainingBalance
    }
}

@Model
final class UserProfile {
    var id: UUID = UUID()
    var name: String
    var birthYear: Int?
    var officialRetirementAge: Int = 67

    // Persisted Retirement Plan calculation inputs (survive app restarts)
    var retirementAge: Double = 55
    var lifeExpectancy: Double = 99
    var monthlyNeedTodayEUR: Double = 2500
    var preReturnPct: Double = 6.0
    var postReturnPct: Double = 5.0
    var inflationPct: Double = 3.0

    init(
        id: UUID = UUID(),
        name: String = "",
        birthYear: Int? = nil,
        officialRetirementAge: Int = 67,
        retirementAge: Double = 55,
        lifeExpectancy: Double = 99,
        monthlyNeedTodayEUR: Double = 2500,
        preReturnPct: Double = 6.0,
        postReturnPct: Double = 5.0,
        inflationPct: Double = 3.0
    ) {
        self.id = id
        self.name = name
        self.birthYear = birthYear
        self.officialRetirementAge = officialRetirementAge
        self.retirementAge = retirementAge
        self.lifeExpectancy = lifeExpectancy
        self.monthlyNeedTodayEUR = monthlyNeedTodayEUR
        self.preReturnPct = preReturnPct
        self.postReturnPct = postReturnPct
        self.inflationPct = inflationPct
    }

    var currentAge: Int? {
        guard let y = birthYear else { return nil }
        let year = Calendar.current.component(.year, from: .now)
        return max(0, min(120, year - y))
    }
}

@Model
final class NetWorthSnapshot {
    @Attribute(.unique) var id: UUID
    var profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var recordedAt: Date
    var label: String
    var grossWealthEUR: Double
    var totalDebtEUR: Double
    var netWorthEUR: Double
    var monthlyNetBalanceEUR: Double

    init(
        id: UUID = UUID(),
        profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        recordedAt: Date = Date(),
        label: String = "",
        grossWealthEUR: Double,
        totalDebtEUR: Double,
        netWorthEUR: Double,
        monthlyNetBalanceEUR: Double = 0
    ) {
        self.id = id
        self.profileId = profileId
        self.recordedAt = recordedAt
        self.label = label.isEmpty ? Self.defaultLabel(for: recordedAt) : label
        self.grossWealthEUR = grossWealthEUR
        self.totalDebtEUR = totalDebtEUR
        self.netWorthEUR = netWorthEUR
        self.monthlyNetBalanceEUR = monthlyNetBalanceEUR
    }

    static func defaultLabel(for date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM yyyy"
        return fmt.string(from: date)
    }
}


@Model
final class WealthPillar {
    @Attribute(.unique) var id: UUID
    var profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var isSampleData: Bool = false
    var name: String
    var category: String
    var taxBucket: String = "Taxable" // "Taxable", "Tax-Advantaged / Locked", "Real Estate / Equity"
    var currentValueEUR: Double
    var projected2030EUR: Double

    init(
        id: UUID = UUID(),
        profileId: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        isSampleData: Bool = false,
        name: String,
        category: String,
        taxBucket: String = "Taxable",
        currentValueEUR: Double,
        projected2030EUR: Double
    ) {
        self.id = id
        self.profileId = profileId
        self.isSampleData = isSampleData
        self.name = name
        self.category = category
        self.taxBucket = taxBucket
        self.currentValueEUR = currentValueEUR
        self.projected2030EUR = projected2030EUR
    }
}

// MARK: - Launch Seed Data (Dummy Values Only — No Personal Data)
enum LaunchDummySeedData {
    static let unownedID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    static func resolveActiveProfile(profiles: [UserProfile], activeProfileID: String) -> UserProfile? {
        if let uuid = UUID(uuidString: activeProfileID),
           let match = profiles.first(where: { $0.id == uuid }) {
            return match
        }
        return profiles.first
    }

    static func populateIfNeeded(context: ModelContext) {
        var existingProfiles = (try? context.fetch(FetchDescriptor<UserProfile>())) ?? []
        let primaryProfile: UserProfile
        if let first = existingProfiles.first {
            primaryProfile = first
        } else {
            let created = UserProfile(name: "Amit", birthYear: 1985, officialRetirementAge: 67)
            context.insert(created)
            existingProfiles = [created]
            primaryProfile = created
        }

        if let allCats = try? context.fetch(FetchDescriptor<CategoryDefinition>()) {
            for c in allCats where c.profileId == unownedID { c.profileId = primaryProfile.id }
            for cat in allCats where cat.name == "Monthly ETF & Gold Investments" || cat.name == "Monthly ETF & Gold Inv." {
                cat.name = "Monthly Investments"
            }
        }
        if let allIncomes = try? context.fetch(FetchDescriptor<IncomeItem>()) {
            for i in allIncomes where i.profileId == unownedID { i.profileId = primaryProfile.id }
        }
        if let allExpenses = try? context.fetch(FetchDescriptor<ExpenseItem>()) {
            for e in allExpenses where e.profileId == unownedID { e.profileId = primaryProfile.id }
        }
        if let allLoans = try? context.fetch(FetchDescriptor<LoanItem>()) {
            for l in allLoans where l.profileId == unownedID { l.profileId = primaryProfile.id }
        }
        if let allPillars = try? context.fetch(FetchDescriptor<WealthPillar>()) {
            for p in allPillars where p.profileId == unownedID { p.profileId = primaryProfile.id }
        }

        for profile in existingProfiles {
            ensureSampleDataIfEmpty(for: profile.id, context: context)
        }

        try? context.save()
    }

    static func ensureSampleDataIfEmpty(for profileId: UUID, context: ModelContext) {
        let cats = ((try? context.fetch(FetchDescriptor<CategoryDefinition>())) ?? []).filter { $0.profileId == profileId }
        let incomes = ((try? context.fetch(FetchDescriptor<IncomeItem>())) ?? []).filter { $0.profileId == profileId }
        let expenses = ((try? context.fetch(FetchDescriptor<ExpenseItem>())) ?? []).filter { $0.profileId == profileId }
        let loans = ((try? context.fetch(FetchDescriptor<LoanItem>())) ?? []).filter { $0.profileId == profileId }
        let pillars = ((try? context.fetch(FetchDescriptor<WealthPillar>())) ?? []).filter { $0.profileId == profileId }

        if cats.isEmpty && incomes.isEmpty && expenses.isEmpty && loans.isEmpty && pillars.isEmpty {
            seedSamplePlan(for: profileId, context: context)
        }
    }

    static func seedSamplePlan(for profileId: UUID, context: ModelContext) {
        let catInvestments = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Monthly Investments",
            symbolName: "chart.line.uptrend.xyaxis",
            colorHex: "#16A34A",
            isInvestmentCategory: true,
            sortOrder: 0
        )
        let catHouse = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "House Expenses / Interest Cost",
            symbolName: "house.fill",
            colorHex: "#2563EB",
            sortOrder: 1
        )
        let catCar = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Car Expenses",
            symbolName: "car.fill",
            colorHex: "#9333EA",
            sortOrder: 2
        )
        let catSubscriptions = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Monthly Subscriptions",
            symbolName: "repeat.circle.fill",
            colorHex: "#0891B2",
            sortOrder: 3
        )
        let catInsurance = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Insurances",
            symbolName: "shield.checkered",
            colorHex: "#4F46E5",
            sortOrder: 4
        )
        let catHolidays = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Holidays",
            symbolName: "airplane",
            colorHex: "#E11D48",
            sortOrder: 5
        )
        let catOther = CategoryDefinition(
            profileId: profileId,
            isSampleData: true,
            name: "Other Expenses",
            symbolName: "cart.fill",
            colorHex: "#EA580C",
            sortOrder: 6
        )

        for c in [catInvestments, catHouse, catCar, catSubscriptions, catInsurance, catHolidays, catOther] {
            context.insert(c)
        }

        context.insert(IncomeItem(profileId: profileId, isSampleData: true, title: "Primary Salary [SAMPLE]", sourceGroup: "Salary", monthlyAmountEUR: 4200.00))
        context.insert(IncomeItem(profileId: profileId, isSampleData: true, title: "Partner Salary [SAMPLE]", sourceGroup: "Salary", monthlyAmountEUR: 3600.00))
        context.insert(IncomeItem(profileId: profileId, isSampleData: true, title: "Govt. Subsidies / Kindergeld [SAMPLE]", sourceGroup: "Govt. Subsidies / Kindergeld", monthlyAmountEUR: 259.00))

        let dummyExpenses: [(String, CategoryDefinition, Double, ExpenseFrequency, String)] = [
            ("iShares Core MSCI World UCITS ETF [SAMPLE]", catInvestments, 1000.00, .monthly, "ETF"),
            ("Vanguard FTSE All-World UCITS ETF [SAMPLE]", catInvestments, 500.00, .monthly, "ETF"),
            ("Xetra-Gold ETC [SAMPLE]", catInvestments, 250.00, .monthly, "Gold ETC"),
            ("Utility Bills — Electricity, Heating & Water [SAMPLE]", catHouse, 240.00, .monthly, "Utilities"),
            ("Fuel, Insurance & Maintenance [SAMPLE]", catCar, 220.00, .monthly, "Auto"),
            ("Streaming, Cloud & Software Subscriptions [SAMPLE]", catSubscriptions, 65.00, .monthly, "Subscriptions"),
            ("Health, Liability & Household Insurances [SAMPLE]", catInsurance, 190.00, .monthly, "Insurance"),
            ("Holiday & Travel Savings [SAMPLE]", catHolidays, 300.00, .monthly, "Travel"),
            ("Groceries & Everyday Other Expenses [SAMPLE]", catOther, 680.00, .monthly, "General")
        ]

        for (title, cat, amt, freq, note) in dummyExpenses {
            context.insert(
                ExpenseItem(
                    profileId: profileId,
                    isSampleData: true,
                    title: title,
                    categoryId: cat.id,
                    categoryNameSnapshot: cat.name,
                    monthlyAmountEUR: amt,
                    isRecurring: freq != .oneTime,
                    frequencyRaw: freq.rawValue,
                    note: note
                )
            )
        }

        let carStart = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 1)) ?? .now
        context.insert(
            LoanItem(
                profileId: profileId,
                isSampleData: true,
                name: "Sample Car Loan [SAMPLE]",
                instituteName: "VW Bank / Audi Bank",
                purposeRaw: CreditPurpose.standardCredit.rawValue,
                principalEUR: 35000.00,
                annualInterestRate: 0.04892,
                monthlyEMI_EUR: 441.30,
                startDate: carStart,
                durationMonths: 96,
                isFullyAmortizing: true,
                fixedInterestYears: 8
            )
        )

        let homeStart = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? .now
        context.insert(
            LoanItem(
                profileId: profileId,
                isSampleData: true,
                name: "Sample Home Mortgage [SAMPLE]",
                instituteName: "ING-DiBa",
                purposeRaw: CreditPurpose.houseCredit.rawValue,
                principalEUR: 420000.00,
                annualInterestRate: 0.035,
                monthlyEMI_EUR: 1890.00,
                startDate: homeStart,
                durationMonths: 240,
                isFullyAmortizing: false,
                fixedInterestYears: 15
            )
        )

        context.insert(WealthPillar(profileId: profileId, isSampleData: true, name: "Real Estate [SAMPLE]", category: "Real Estate", currentValueEUR: 500000.00, projected2030EUR: 560000.00))
        context.insert(WealthPillar(profileId: profileId, isSampleData: true, name: "Global ETFs & Gold ETCs [SAMPLE]", category: "ETFs", currentValueEUR: 180000.00, projected2030EUR: 250000.00))
        context.insert(WealthPillar(profileId: profileId, isSampleData: true, name: "Pension & Retirement Plan [SAMPLE]", category: "Pension", currentValueEUR: 95000.00, projected2030EUR: 140000.00))
        context.insert(WealthPillar(profileId: profileId, isSampleData: true, name: "Cash & Reserves [SAMPLE]", category: "Cash", currentValueEUR: 45000.00, projected2030EUR: 50000.00))
    }

    static func deleteAllData(for profileId: UUID, context: ModelContext) {
        ((try? context.fetch(FetchDescriptor<ExpenseItem>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<IncomeItem>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<CategoryDefinition>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<LoanItem>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
        ((try? context.fetch(FetchDescriptor<WealthPillar>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
    }
}

// MARK: - Hex Color Helper
extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&int) else { return nil }
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        default:
            return nil
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }

    func toHexString() -> String? {
        let uiColor = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        guard uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        let ri = Int((max(0, min(1, r)) * 255.0).rounded())
        let gi = Int((max(0, min(1, g)) * 255.0).rounded())
        let bi = Int((max(0, min(1, b)) * 255.0).rounded())
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }
}


// MARK: - Modern Fintech Theme Palette (Slate-Blue & Warm-Amber)
enum AppTheme {
    static let slateBlue = Color(hex: "#6C9ADA") ?? .blue
    static let warmAmber = Color(hex: "#E19E44") ?? .orange
    static let espresso = Color(hex: "#1E1B1A") ?? .primary
    static let bronze = Color(hex: "#946B4E") ?? .brown
    static let iceGray = Color(hex: "#D7DCE3") ?? Color(.systemGroupedBackground)
    static let mistBlue = Color(hex: "#B9C4D2") ?? Color(.secondarySystemFill)
    static let coolMuted = Color(hex: "#969BA1") ?? .secondary
}

// MARK: - Merchant & Provider Logo Badge Catalog
struct MerchantBadgeStyle {
    let label: String       // Short monogram or nil to use SF Symbol
    let systemImage: String
    let backgroundHex: String
    let foregroundHex: String
}

enum MerchantLogoCatalog {
    static func resolve(title: String, note: String = "", fallbackSymbol: String = "circle.grid.2x2.fill", fallbackHex: String = "#6C9ADA") -> MerchantBadgeStyle {
        let key = (title + " " + note).lowercased()

        // Streaming & Digital Subscriptions
        if key.contains("spotify") {
            return .init(label: "S", systemImage: "music.note", backgroundHex: "#1DB954", foregroundHex: "#FFFFFF")
        }
        if key.contains("netflix") {
            return .init(label: "N", systemImage: "play.tv.fill", backgroundHex: "#E50914", foregroundHex: "#FFFFFF")
        }
        if key.contains("prime") || key.contains("amazon prime") {
            return .init(label: "P", systemImage: "play.rectangle.fill", backgroundHex: "#00A8E1", foregroundHex: "#FFFFFF")
        }
        if key.contains("amazon") {
            return .init(label: "a", systemImage: "shippingbox.fill", backgroundHex: "#232F3E", foregroundHex: "#FF9900")
        }
        if key.contains("disney") {
            return .init(label: "D+", systemImage: "sparkles.tv.fill", backgroundHex: "#113CCF", foregroundHex: "#FFFFFF")
        }
        if key.contains("youtube") {
            return .init(label: "", systemImage: "play.rectangle.fill", backgroundHex: "#FF0000", foregroundHex: "#FFFFFF")
        }
        if key.contains("icloud") || key.contains("apple") {
            return .init(label: "", systemImage: "apple.logo", backgroundHex: "#1E1B1A", foregroundHex: "#FFFFFF")
        }
        if key.contains("openai") || key.contains("chatgpt") || key.contains("gemini") || key.contains("cloud") || key.contains("software") {
            return .init(label: "", systemImage: "cloud.fill", backgroundHex: "#6C9ADA", foregroundHex: "#FFFFFF")
        }

        // Telecom, Telephone & Internet
        if key.contains("telekom") || key.contains("o2") || key.contains("vodafone") || key.contains("1&1") || key.contains("telephone") || key.contains("telefon") || key.contains("mobile") || key.contains("handy") || key.contains("phone") || key.contains("sim") {
            return .init(label: "", systemImage: "phone.fill", backgroundHex: "#6C9ADA", foregroundHex: "#FFFFFF")
        }
        if key.contains("internet") || key.contains("wifi") || key.contains("wi-fi") || key.contains("dsl") || key.contains("fiber") || key.contains("fritz") {
            return .init(label: "", systemImage: "wifi", backgroundHex: "#4A78B8", foregroundHex: "#FFFFFF")
        }

        // Utilities: Electricity, Heating, Gas, Water
        if key.contains("electric") || key.contains("strom") || key.contains("enbw") || key.contains("vattenfall") || key.contains("e.on") || key.contains("eon") || key.contains("lichtblick") || key.contains("power") {
            return .init(label: "", systemImage: "bolt.fill", backgroundHex: "#E19E44", foregroundHex: "#1E1B1A")
        }
        if key.contains("water") || key.contains("wasser") {
            return .init(label: "", systemImage: "drop.fill", backgroundHex: "#5B9BD5", foregroundHex: "#FFFFFF")
        }
        if key.contains("gas") || key.contains("heat") || key.contains("heiz") {
            return .init(label: "", systemImage: "flame.fill", backgroundHex: "#D97742", foregroundHex: "#FFFFFF")
        }
        if key.contains("utility") || key.contains("utilities") || key.contains("nebenkosten") {
            return .init(label: "", systemImage: "house.and.flag.fill", backgroundHex: "#946B4E", foregroundHex: "#FFFFFF")
        }

        // Investments & Gold
        if key.contains("gold") || key.contains("xetra") || key.contains("euw") || key.contains("etc") {
            return .init(label: "Au", systemImage: "circle.fill", backgroundHex: "#E19E44", foregroundHex: "#1E1B1A")
        }
        if key.contains("etf") || key.contains("ishares") || key.contains("vanguard") || key.contains("msci") || key.contains("nasdaq") || key.contains("s&p") {
            return .init(label: "", systemImage: "chart.line.uptrend.xyaxis", backgroundHex: "#1E1B1A", foregroundHex: "#6C9ADA")
        }

        // Auto & Transport
        if key.contains("fuel") || key.contains("petrol") || key.contains("diesel") || key.contains("tank") || key.contains("ev") || key.contains("charge") {
            return .init(label: "", systemImage: "fuelpump.fill", backgroundHex: "#946B4E", foregroundHex: "#FFFFFF")
        }
        if key.contains("car") || key.contains("auto") || key.contains("vw") || key.contains("kfz") {
            return .init(label: "", systemImage: "car.fill", backgroundHex: "#1E1B1A", foregroundHex: "#FFFFFF")
        }

        // Insurance, Travel & Everyday
        if key.contains("insurance") || key.contains("versicherung") || key.contains("allianz") || key.contains("huk") || key.contains("health") || key.contains("haftpflicht") {
            return .init(label: "", systemImage: "shield.checkered", backgroundHex: "#4A78B8", foregroundHex: "#FFFFFF")
        }
        if key.contains("holiday") || key.contains("travel") || key.contains("flight") || key.contains("hotel") || key.contains("urlaub") {
            return .init(label: "", systemImage: "airplane", backgroundHex: "#E19E44", foregroundHex: "#1E1B1A")
        }
        if key.contains("grocery") || key.contains("groceries") || key.contains("rewe") || key.contains("edeka") || key.contains("lidl") || key.contains("aldi") || key.contains("dm") {
            return .init(label: "", systemImage: "cart.fill", backgroundHex: "#946B4E", foregroundHex: "#FFFFFF")
        }

        return .init(label: "", systemImage: fallbackSymbol, backgroundHex: fallbackHex, foregroundHex: "#FFFFFF")
    }
}

struct MerchantLogoBadge: View {
    let title: String
    var note: String = ""
    var fallbackSymbol: String = "circle.grid.2x2.fill"
    var fallbackHex: String = "#6C9ADA"
    var size: CGFloat = 34

    var body: some View {
        let style = MerchantLogoCatalog.resolve(
            title: title,
            note: note,
            fallbackSymbol: fallbackSymbol,
            fallbackHex: fallbackHex
        )
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill((Color(hex: style.backgroundHex) ?? AppTheme.slateBlue).gradient)
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .stroke(.white.opacity(0.28), lineWidth: 1)
            if !style.label.isEmpty {
                Text(style.label)
                    .font(.system(size: size * 0.44, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hex: style.foregroundHex) ?? .white)
            } else {
                Image(systemName: style.systemImage)
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(Color(hex: style.foregroundHex) ?? .white)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.08), radius: 3, x: 0, y: 1.5)
    }
}

// MARK: - Shared Currency Toggle Button
struct CurrencyToggleButton: View {
    @Binding var currencyRaw: String

    private var currency: AppCurrency {
        AppCurrency(rawValue: currencyRaw) ?? .eur
    }

    var body: some View {
        Button {
            currencyRaw = (currency == .eur) ? AppCurrency.inr.rawValue : AppCurrency.eur.rawValue
        } label: {
            Text(currency.rawValue)
                .font(.caption.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
        }
        .buttonStyle(.borderedProminent)
        .tint(AppTheme.slateBlue.opacity(0.18))
        .accessibilityLabel("Currency: \(currency.rawValue). Tap to switch currency")
    }
}

// MARK: - Local JSON Backup / Restore DTOs
struct TumdiFinanceBackupDTO: Codable {
    let exportedAt: Date
    let categories: [CategoryDTO]
    let incomes: [IncomeDTO]
    let expenses: [ExpenseDTO]
    let loans: [LoanDTO]
    let pillars: [WealthPillarDTO]

    struct CategoryDTO: Codable {
        let id: UUID
        let name: String
        let symbolName: String
        let colorHex: String
        let isInvestmentCategory: Bool
        let sortOrder: Int
    }
    struct IncomeDTO: Codable {
        let id: UUID
        let title: String
        let sourceGroup: String
        let monthlyAmountEUR: Double
    }
    struct ExpenseDTO: Codable {
        let id: UUID
        let title: String
        let categoryId: UUID
        let categoryNameSnapshot: String
        let monthlyAmountEUR: Double
        let isRecurring: Bool
        let frequencyRaw: String?
        let note: String
    }
    struct LoanDTO: Codable {
        let id: UUID
        let name: String
        let instituteName: String
        let purposeRaw: String
        let principalEUR: Double
        let annualInterestRate: Double
        let monthlyEMI_EUR: Double
        let startDate: Date
        let durationMonths: Int
        let isFullyAmortizing: Bool
        let fixedInterestYears: Int
        let annualSondertilgungEUR: Double
        let postFixedRefinanceRate: Double
    }
    struct WealthPillarDTO: Codable {
        let id: UUID
        let name: String
        let category: String
        let taxBucket: String
        let currentValueEUR: Double
        let projected2030EUR: Double
    }
}

enum LocalBackupManager {
    static func exportJSON(context: ModelContext) -> URL? {
        let categories = (try? context.fetch(FetchDescriptor<CategoryDefinition>())) ?? []
        let incomes = (try? context.fetch(FetchDescriptor<IncomeItem>())) ?? []
        let expenses = (try? context.fetch(FetchDescriptor<ExpenseItem>())) ?? []
        let loans = (try? context.fetch(FetchDescriptor<LoanItem>())) ?? []
        let pillars = (try? context.fetch(FetchDescriptor<WealthPillar>())) ?? []

        let dto = TumdiFinanceBackupDTO(
            exportedAt: Date(),
            categories: categories.map { .init(id: $0.id, name: $0.name, symbolName: $0.symbolName, colorHex: $0.colorHex, isInvestmentCategory: $0.isInvestmentCategory, sortOrder: $0.sortOrder) },
            incomes: incomes.map { .init(id: $0.id, title: $0.title, sourceGroup: $0.sourceGroup, monthlyAmountEUR: $0.monthlyAmountEUR) },
            expenses: expenses.map { .init(id: $0.id, title: $0.title, categoryId: $0.categoryId, categoryNameSnapshot: $0.categoryNameSnapshot, monthlyAmountEUR: $0.monthlyAmountEUR, isRecurring: $0.isRecurring, frequencyRaw: $0.frequencyRaw, note: $0.note) },
            loans: loans.map { .init(id: $0.id, name: $0.name, instituteName: $0.instituteName, purposeRaw: $0.purposeRaw, principalEUR: $0.principalEUR, annualInterestRate: $0.annualInterestRate, monthlyEMI_EUR: $0.monthlyEMI_EUR, startDate: $0.startDate, durationMonths: $0.durationMonths, isFullyAmortizing: $0.isFullyAmortizing, fixedInterestYears: $0.fixedInterestYears, annualSondertilgungEUR: $0.annualSondertilgungEUR, postFixedRefinanceRate: $0.postFixedRefinanceRate) },
            pillars: pillars.map { .init(id: $0.id, name: $0.name, category: $0.category, taxBucket: $0.taxBucket, currentValueEUR: $0.currentValueEUR, projected2030EUR: $0.projected2030EUR) }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(dto) else { return nil }
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("TumdiFinance_Backup.json")
        try? data.write(to: tempURL, options: .atomic)
        return tempURL
    }

    static func importJSON(from url: URL, context: ModelContext) -> Bool {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return false }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let dto = try? decoder.decode(TumdiFinanceBackupDTO.self, from: data) else { return false }

        (try? context.fetch(FetchDescriptor<ExpenseItem>()))?.forEach { context.delete($0) }
        (try? context.fetch(FetchDescriptor<IncomeItem>()))?.forEach { context.delete($0) }
        (try? context.fetch(FetchDescriptor<CategoryDefinition>()))?.forEach { context.delete($0) }
        (try? context.fetch(FetchDescriptor<LoanItem>()))?.forEach { context.delete($0) }
        (try? context.fetch(FetchDescriptor<WealthPillar>()))?.forEach { context.delete($0) }

        for c in dto.categories {
            context.insert(CategoryDefinition(id: c.id, profileId: LaunchDummySeedData.resolveActiveProfile(profiles: ((try? context.fetch(FetchDescriptor<UserProfile>())) ?? []), activeProfileID: UserDefaults.standard.string(forKey: "activeProfileID") ?? "")?.id ?? LaunchDummySeedData.unownedID, isSampleData: false, name: c.name, symbolName: c.symbolName, colorHex: c.colorHex, isInvestmentCategory: c.isInvestmentCategory, sortOrder: c.sortOrder))
        }
        for i in dto.incomes {
            context.insert(IncomeItem(id: i.id, profileId: LaunchDummySeedData.resolveActiveProfile(profiles: ((try? context.fetch(FetchDescriptor<UserProfile>())) ?? []), activeProfileID: UserDefaults.standard.string(forKey: "activeProfileID") ?? "")?.id ?? LaunchDummySeedData.unownedID, isSampleData: false, title: i.title, sourceGroup: i.sourceGroup, monthlyAmountEUR: i.monthlyAmountEUR))
        }
        for e in dto.expenses {
            let resolvedFreq = e.frequencyRaw ?? (e.isRecurring ? ExpenseFrequency.monthly.rawValue : ExpenseFrequency.oneTime.rawValue)
            context.insert(ExpenseItem(id: e.id, title: e.title, categoryId: e.categoryId, categoryNameSnapshot: e.categoryNameSnapshot, monthlyAmountEUR: e.monthlyAmountEUR, isRecurring: e.isRecurring, frequencyRaw: resolvedFreq, note: e.note))
        }
        for l in dto.loans {
            context.insert(LoanItem(id: l.id, profileId: LaunchDummySeedData.resolveActiveProfile(profiles: ((try? context.fetch(FetchDescriptor<UserProfile>())) ?? []), activeProfileID: UserDefaults.standard.string(forKey: "activeProfileID") ?? "")?.id ?? LaunchDummySeedData.unownedID, isSampleData: false, name: l.name, instituteName: l.instituteName, purposeRaw: l.purposeRaw, principalEUR: l.principalEUR, annualInterestRate: l.annualInterestRate, monthlyEMI_EUR: l.monthlyEMI_EUR, startDate: l.startDate, durationMonths: l.durationMonths, isFullyAmortizing: l.isFullyAmortizing, fixedInterestYears: l.fixedInterestYears, annualSondertilgungEUR: l.annualSondertilgungEUR, postFixedRefinanceRate: l.postFixedRefinanceRate))
        }
        for p in dto.pillars {
            context.insert(WealthPillar(id: p.id, profileId: LaunchDummySeedData.resolveActiveProfile(profiles: ((try? context.fetch(FetchDescriptor<UserProfile>())) ?? []), activeProfileID: UserDefaults.standard.string(forKey: "activeProfileID") ?? "")?.id ?? LaunchDummySeedData.unownedID, isSampleData: false, name: p.name, category: p.category, taxBucket: p.taxBucket, currentValueEUR: p.currentValueEUR, projected2030EUR: p.projected2030EUR))
        }
        try? context.save()
        return true
    }

    static func exportCSV(context: ModelContext, profileId: UUID) -> URL? {
        let pillars = ((try? context.fetch(FetchDescriptor<WealthPillar>())) ?? []).filter { $0.profileId == profileId }
        let loans = ((try? context.fetch(FetchDescriptor<LoanItem>())) ?? []).filter { $0.profileId == profileId }
        let incomes = ((try? context.fetch(FetchDescriptor<IncomeItem>())) ?? []).filter { $0.profileId == profileId }
        let expenses = ((try? context.fetch(FetchDescriptor<ExpenseItem>())) ?? []).filter { $0.profileId == profileId }
        let snapshots = ((try? context.fetch(FetchDescriptor<NetWorthSnapshot>())) ?? []).filter { $0.profileId == profileId }.sorted { $0.recordedAt < $1.recordedAt }

        func esc(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }

        var lines: [String] = []
        lines.append("Section,Title,Category_or_Group,Amount_EUR,Secondary_EUR,Date_or_Note")

        for p in pillars {
            lines.append([
                "Wealth",
                esc(p.name),
                esc(p.category),
                String(format: "%.2f", p.currentValueEUR),
                String(format: "%.2f", p.projected2030EUR),
                esc(p.taxBucket)
            ].joined(separator: ","))
        }

        for l in loans {
            lines.append([
                "Credit",
                esc(l.name),
                esc(l.instituteName),
                String(format: "%.2f", l.currentRemainingBalanceEUR),
                String(format: "%.2f", l.monthlyEMI_EUR),
                esc(l.repaymentTypeBadge)
            ].joined(separator: ","))
        }

        for inc in incomes {
            lines.append([
                "Income",
                esc(inc.title),
                esc(inc.sourceGroup),
                String(format: "%.2f", inc.monthlyAmountEUR),
                "0.00",
                esc("Monthly Inflow")
            ].joined(separator: ","))
        }

        for exp in expenses {
            lines.append([
                "Expense",
                esc(exp.title),
                esc(exp.categoryNameSnapshot),
                String(format: "%.2f", exp.monthlyNormalizedAmountEUR),
                String(format: "%.2f", exp.monthlyAmountEUR),
                esc(exp.frequency.rawValue)
            ].joined(separator: ","))
        }

        let df = ISO8601DateFormatter()
        for snap in snapshots {
            lines.append([
                "NetWorthSnapshot",
                esc(snap.label),
                "Net Worth",
                String(format: "%.2f", snap.netWorthEUR),
                String(format: "%.2f", snap.grossWealthEUR),
                esc(df.string(from: snap.recordedAt))
            ].joined(separator: ","))
        }

        let csvString = lines.joined(separator: "\n")
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("TumdiFinance_Export.csv")
        try? csvString.data(using: .utf8)?.write(to: tempURL, options: .atomic)
        return tempURL
    }
}


// MARK: - Distinct Per-Tab Visual Themes
struct TabVisualTheme {
    let tabName: String
    let accentHex: String
    let subTileBgHex: String
    let subTileBorderHex: String
    let summaryGradStartHex: String
    let summaryGradEndHex: String
    let screenBgGradStartHex: String
    let screenBgGradEndHex: String

    var accent: Color { Color(hex: accentHex) ?? .blue }
    var subTileBg: Color { Color(hex: subTileBgHex) ?? Color(.secondarySystemGroupedBackground) }
    var subTileBorder: Color { Color(hex: subTileBorderHex) ?? accent.opacity(0.28) }
    var summaryGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(hex: summaryGradStartHex) ?? Color(.darkGray),
                Color(hex: summaryGradEndHex) ?? .black
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    var screenBackgroundGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(hex: screenBgGradStartHex) ?? Color(.systemGroupedBackground),
                Color(hex: screenBgGradEndHex) ?? Color(.systemGroupedBackground)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // 1. Overview: Warm Amber & Espresso-Slate Vault Theme
    static let overview = TabVisualTheme(
        tabName: "Overview",
        accentHex: "#E19E44",
        subTileBgHex: "#231E1B",
        subTileBorderHex: "#E19E44",
        summaryGradStartHex: "#14110F",
        summaryGradEndHex: "#3B2814",
        screenBgGradStartHex: "#12100E",
        screenBgGradEndHex: "#1B1612"
    )

    // 2. Monthly: Emerald & Deep Forest Cashflow Theme
    static let monthly = TabVisualTheme(
        tabName: "Monthly",
        accentHex: "#10B981",
        subTileBgHex: "#13221C",
        subTileBorderHex: "#10B981",
        summaryGradStartHex: "#081712",
        summaryGradEndHex: "#11382B",
        screenBgGradStartHex: "#0B1410",
        screenBgGradEndHex: "#101E18"
    )

    // 3. Credits: Royal Indigo & Sapphire Debt Theme
    static let credits = TabVisualTheme(
        tabName: "Credits",
        accentHex: "#6366F1",
        subTileBgHex: "#171A2B",
        subTileBorderHex: "#6366F1",
        summaryGradStartHex: "#0E1022",
        summaryGradEndHex: "#1E244D",
        screenBgGradStartHex: "#0D0F1C",
        screenBgGradEndHex: "#13172B"
    )

    // 4. Indices: Cyan & Midnight Teal Market Theme
    static let indices = TabVisualTheme(
        tabName: "Indices",
        accentHex: "#06B6D4",
        subTileBgHex: "#112228",
        subTileBorderHex: "#06B6D4",
        summaryGradStartHex: "#08171C",
        summaryGradEndHex: "#103947",
        screenBgGradStartHex: "#0A1317",
        screenBgGradEndHex: "#0E1D23"
    )

    // 5. Retire: Rose-Gold & Plum Horizon Theme
    static let retire = TabVisualTheme(
        tabName: "Retire",
        accentHex: "#F43F5E",
        subTileBgHex: "#26151C",
        subTileBorderHex: "#F43F5E",
        summaryGradStartHex: "#1B0C12",
        summaryGradEndHex: "#421728",
        screenBgGradStartHex: "#140B0F",
        screenBgGradEndHex: "#1F1017"
    )
}

// MARK: - Two-Color Theme + Auto-Adapted WCAG Font Contrast
struct AdaptiveThemePalette {
    let mainHex: String
    let gradientBgHex: String
    let colorScheme: ColorScheme

    var mainColor: Color { Color(hex: mainHex) ?? .blue }
    var gradientColor: Color { Color(hex: gradientBgHex) ?? .blue }

    var cardBackground: Color {
        colorScheme == .dark ? (Color(hex: "#141821") ?? .black) : (Color(hex: "#FFFFFF") ?? .white)
    }

    var subTileBackground: Color {
        colorScheme == .dark ? (Color(hex: "#1E2430") ?? .secondary) : (Color(hex: "#F1F5F9") ?? .secondary)
    }

    var primaryInk: Color {
        Self.bestInk(forHex: colorScheme == .dark ? "#141821" : "#FFFFFF")
    }

    var secondaryInk: Color {
        colorScheme == .dark ? (Color(hex: "#CBD5E1") ?? .secondary) : (Color(hex: "#475569") ?? .secondary)
    }

    var accentInk: Color {
        Self.bestInk(forHex: mainHex)
    }

    var screenGradient: LinearGradient {
        let base = colorScheme == .dark ? (Color(hex: "#0B0E14") ?? .black) : (Color(hex: "#F8FAFC") ?? .white)
        return LinearGradient(
            colors: [
                base,
                gradientColor.opacity(colorScheme == .dark ? 0.24 : 0.18),
                mainColor.opacity(colorScheme == .dark ? 0.14 : 0.08)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func bestInk(forHex hex: String) -> Color {
        let bgLum = relativeLuminance(hex: hex)
        let darkLum = relativeLuminance(hex: "#0F172A")
        let lightLum = relativeLuminance(hex: "#FFFFFF")
        let contrastDark = (max(bgLum, darkLum) + 0.05) / (min(bgLum, darkLum) + 0.05)
        let contrastLight = (max(bgLum, lightLum) + 0.05) / (min(bgLum, lightLum) + 0.05)
        return contrastDark >= contrastLight ? (Color(hex: "#0F172A") ?? .black) : (Color(hex: "#FFFFFF") ?? .white)
    }

    private static func relativeLuminance(hex: String) -> Double {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        func channel(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }
}

// MARK: - High-Contrast Layered Glass Theme & Adaptive Ink Engine (v31)
struct GlassTabSpec {
    let index: Int
    let title: String
    let mainHex: String
    let gradientBgHex: String

    static let all: [GlassTabSpec] = [
        .init(index: 0, title: "Overview", mainHex: "#1D4ED8", gradientBgHex: "#93C5FD"),
        .init(index: 1, title: "Monthly",  mainHex: "#0F766E", gradientBgHex: "#5EEAD4"),
        .init(index: 2, title: "Credits",  mainHex: "#4338CA", gradientBgHex: "#A5B4FC"),
        .init(index: 3, title: "Indices",  mainHex: "#0369A1", gradientBgHex: "#7DD3FC"),
        .init(index: 4, title: "Retire",   mainHex: "#B45309", gradientBgHex: "#FCD34D")
    ]

    static func spec(forTab index: Int) -> GlassTabSpec {
        all.first(where: { $0.index == index }) ?? all[0]
    }
}

struct GlassThemeEngine {
    let mainHex: String
    let gradientBgHex: String
    let colorScheme: ColorScheme

    var mainColor: Color { Color(hex: mainHex) ?? (Color(hex: "#1D4ED8") ?? .blue) }
    var gradientColor: Color { Color(hex: gradientBgHex) ?? (Color(hex: "#93C5FD") ?? .blue) }

    var isDark: Bool { colorScheme == .dark }

    // Card & Hero surfaces: clean, high-contrast frosted glass in both Bright and Dark modes
    var glassFill: Color {
        isDark ? (Color(hex: "#121826")?.opacity(0.92) ?? Color(.secondarySystemBackground)) : Color.white.opacity(0.84)
    }

    var heroGlassFill: Color {
        isDark ? (Color(hex: "#151D2E")?.opacity(0.95) ?? Color(.secondarySystemBackground)) : Color.white.opacity(0.88)
    }

    var insetGlassFill: Color {
        isDark ? (Color(hex: "#1B2438")?.opacity(0.90) ?? Color(.tertiarySystemBackground)) : Color.white.opacity(0.76)
    }

    // High-contrast readable ink on hero & glass cards in BOTH Bright Mode and Dark Mode
    var heroPrimaryInk: Color {
        isDark ? (Color(hex: "#F8FAFC") ?? .white) : (Color(hex: "#0F172A") ?? .black)
    }

    var heroSecondaryInk: Color {
        isDark ? (Color(hex: "#CBD5E1") ?? .secondary) : (Color(hex: "#334155") ?? .secondary)
    }

    var heroMutedInk: Color {
        isDark ? (Color(hex: "#94A3B8") ?? .secondary) : (Color(hex: "#475569") ?? .secondary)
    }

    var heroDividerColor: Color {
        isDark ? Color.white.opacity(0.14) : (Color(hex: "#0F172A") ?? .black).opacity(0.12)
    }

    var accentBadgeBg: Color {
        isDark ? mainColor.opacity(0.24) : mainColor.opacity(0.14)
    }

    var accentBadgeInk: Color {
        isDark ? (Color(hex: "#93C5FD") ?? mainColor).opacity(0.95) : mainColor
    }

    var glassBorder: LinearGradient {
        LinearGradient(
            colors: [
                isDark ? Color.white.opacity(0.22) : Color.white,
                mainColor.opacity(isDark ? 0.36 : 0.42),
                isDark ? Color.white.opacity(0.10) : gradientColor.opacity(0.55)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var insetBorder: LinearGradient {
        LinearGradient(
            colors: [
                isDark ? Color.white.opacity(0.16) : Color.white.opacity(0.95),
                mainColor.opacity(isDark ? 0.22 : 0.24)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var primaryInk: Color {
        Self.bestInk(forHex: isDark ? "#121826" : "#F8FAFC")
    }

    var secondaryInk: Color {
        isDark ? (Color(hex: "#CBD5E1") ?? .secondary) : (Color(hex: "#475569") ?? .secondary)
    }

    var accentInk: Color {
        Self.bestInk(forHex: mainHex)
    }

    var ambientGlassGradient: LinearGradient {
        let topBase = isDark ? (Color(hex: "#080C14") ?? .black) : (Color(hex: "#E8EFF8") ?? .white)
        let midGlow = isDark ? mainColor.opacity(0.16) : gradientColor.opacity(0.48)
        let accentWash = isDark ? (Color(hex: "#0F172A") ?? .black).opacity(0.85) : mainColor.opacity(0.16)
        let bottomBase = isDark ? (Color(hex: "#070A10") ?? .black) : (Color(hex: "#DCE6F3") ?? .white)
        return LinearGradient(
            colors: [topBase, midGlow, accentWash, bottomBase],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var heroGlassGradient: LinearGradient {
        if isDark {
            return LinearGradient(
                colors: [
                    Color(hex: "#172033")?.opacity(0.96) ?? Color(.secondarySystemBackground),
                    Color(hex: "#111827")?.opacity(0.96) ?? Color(.systemBackground),
                    mainColor.opacity(0.18)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            return LinearGradient(
                colors: [
                    Color.white.opacity(0.92),
                    gradientColor.opacity(0.28),
                    mainColor.opacity(0.11)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    static func bestInk(forHex hex: String) -> Color {
        let bgLum = relativeLuminance(hex: hex)
        let darkLum = relativeLuminance(hex: "#0F172A")
        let lightLum = relativeLuminance(hex: "#FFFFFF")
        let contrastDark = (max(bgLum, darkLum) + 0.05) / (min(bgLum, darkLum) + 0.05)
        let contrastLight = (max(bgLum, lightLum) + 0.05) / (min(bgLum, lightLum) + 0.05)
        return contrastDark >= contrastLight ? (Color(hex: "#0F172A") ?? .black) : (Color(hex: "#FFFFFF") ?? .white)
    }

    private static func relativeLuminance(hex: String) -> Double {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        func channel(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }
}

struct GlassPanelModifier: ViewModifier {
    let theme: GlassThemeEngine
    var cornerRadius: CGFloat = 22

    func body(content: Content) -> some View {
        content
            .background(
                LinearGradient(
                    colors: theme.isDark
                        ? [Color(hex: "#131A29")?.opacity(0.95) ?? Color(.secondarySystemBackground), Color(hex: "#0E1420")?.opacity(0.95) ?? Color(.systemBackground)]
                        : [Color.white.opacity(0.94), Color(hex: "#F1F5F9")?.opacity(0.90) ?? .white],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(theme.glassBorder, lineWidth: 1.2)
            )
            .shadow(color: Color.black.opacity(theme.isDark ? 0.36 : 0.08), radius: 10, x: 0, y: 5)
    }
}

struct GlassHeroModifier: ViewModifier {
    let theme: GlassThemeEngine
    var cornerRadius: CGFloat = 24

    func body(content: Content) -> some View {
        content
            .background(
                theme.heroGlassGradient,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(theme.glassBorder, lineWidth: 1.35)
            )
            .shadow(color: Color.black.opacity(theme.isDark ? 0.38 : 0.12), radius: 12, x: 0, y: 6)
    }
}

struct GlassInsetModifier: ViewModifier {
    let theme: GlassThemeEngine
    var cornerRadius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .background(theme.insetGlassFill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(theme.insetBorder, lineWidth: 0.9)
            )
    }
}

extension View {
    func glassPanel(theme: GlassThemeEngine, cornerRadius: CGFloat = 22) -> some View {
        modifier(GlassPanelModifier(theme: theme, cornerRadius: cornerRadius))
    }

    func glassHero(theme: GlassThemeEngine, cornerRadius: CGFloat = 24) -> some View {
        modifier(GlassHeroModifier(theme: theme, cornerRadius: cornerRadius))
    }

    func glassInset(theme: GlassThemeEngine, cornerRadius: CGFloat = 14) -> some View {
        modifier(GlassInsetModifier(theme: theme, cornerRadius: cornerRadius))
    }
}


// MARK: - Shared Multi-Profile Switcher & Manager (All Tabs)
struct ProfileToolbarButton: View {
    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]
    @Binding var activeProfileID: String
    @State private var showManager = false

    private var activeProfile: UserProfile? {
        if let uuid = UUID(uuidString: activeProfileID),
           let match = profiles.first(where: { $0.id == uuid }) {
            return match
        }
        return profiles.first
    }

    var body: some View {
        Button {
            showManager = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "person.circle.fill")
                Text(activeProfile?.name.isEmpty == false ? (activeProfile?.name ?? "Profile") : "Profile")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.08), in: Capsule())
        }
        .sheet(isPresented: $showManager) {
            ProfileManagerSheet(activeProfileID: $activeProfileID)
        }
    }
}

struct ProfileManagerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]
    @Binding var activeProfileID: String

    @State private var showAddForm = false
    @State private var editingProfile: UserProfile?

    private var currentActiveID: UUID? {
        if let uuid = UUID(uuidString: activeProfileID),
           profiles.contains(where: { $0.id == uuid }) {
            return uuid
        }
        return profiles.first?.id
    }

    var body: some View {
        NavigationStack {
            List {
                if profiles.isEmpty {
                    Section {
                        Text("No profiles yet. Tap \"Add Profile\" below to create one.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("Switch Active Finance Plan") {
                        ForEach(profiles) { profile in
                            let isActive = (profile.id == currentActiveID)
                            HStack(spacing: 12) {
                                Button {
                                    activeProfileID = profile.id.uuidString
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(profile.name.isEmpty ? "Unnamed Profile" : profile.name)
                                                .font(.body.weight(isActive ? .semibold : .regular))
                                                .foregroundStyle(.primary)
                                            HStack(spacing: 8) {
                                                if let by = profile.birthYear, let age = profile.currentAge {
                                                    Text("Born \(by.formatted(.number.grouping(.never))) • Age \(age)")
                                                } else {
                                                    Text("Birth year not set")
                                                }
                                                Text("• Official Ret: \(profile.officialRetirementAge)")
                                            }
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                    }
                                }
                                .buttonStyle(.plain)

                                Button {
                                    editingProfile = profile
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                        .padding(6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .onDelete { indexSet in
                            for idx in indexSet {
                                let p = profiles[idx]
                                let wasActive = (p.id.uuidString == activeProfileID)
                                LaunchDummySeedData.deleteAllData(for: p.id, context: context)
                                context.delete(p)
                                if wasActive {
                                    let remaining = profiles.filter { $0.id != p.id }
                                    if let next = remaining.first {
                                        LaunchDummySeedData.ensureSampleDataIfEmpty(for: next.id, context: context)
                                        activeProfileID = next.id.uuidString
                                    } else {
                                        activeProfileID = ""
                                    }
                                }
                            }
                            try? context.save()
                        }
                    }
                }

                Section {
                    Button {
                        showAddForm = true
                    } label: {
                        Label("Add Profile", systemImage: "person.badge.plus")
                    }
                }
            }
            .navigationTitle("Profiles")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showAddForm) {
                ProfileFormSheet(modeTitle: "New Profile", existing: nil) { name, birthYear, officialRet in
                    let p = UserProfile(name: name, birthYear: birthYear, officialRetirementAge: officialRet)
                    context.insert(p)
                    LaunchDummySeedData.seedSamplePlan(for: p.id, context: context)
                    try? context.save()
                    activeProfileID = p.id.uuidString
                }
            }
            .sheet(item: $editingProfile) { profile in
                ProfileFormSheet(modeTitle: "Edit Profile", existing: profile) { name, birthYear, officialRet in
                    profile.name = name
                    profile.birthYear = birthYear
                    profile.officialRetirementAge = officialRet
                    if let age = profile.currentAge, profile.retirementAge < Double(age) {
                        profile.retirementAge = Double(age)
                    }
                    if profile.retirementAge > Double(officialRet) {
                        profile.retirementAge = Double(officialRet)
                    }
                    try? context.save()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ProfileFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let modeTitle: String
    @State private var name: String
    @State private var birthYearText: String
    @State private var officialRetirementAgeText: String
    let onSave: (String, Int?, Int) -> Void

    private var currentYear: Int {
        Calendar.current.component(.year, from: .now)
    }

    init(modeTitle: String, existing: UserProfile?, onSave: @escaping (String, Int?, Int) -> Void) {
        self.modeTitle = modeTitle
        _name = State(initialValue: existing?.name ?? "")
        _birthYearText = State(initialValue: existing?.birthYear.map { String($0) } ?? "")
        _officialRetirementAgeText = State(initialValue: String(existing?.officialRetirementAge ?? 67))
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Personal Profile") {
                    TextField("Name (e.g., Alex)", text: $name)
                    TextField("Birth Year (e.g., 1988)", text: $birthYearText)
                        .keyboardType(.numberPad)
                }
                Section("Retirement Setting") {
                    TextField("Official Retirement Age (default 67)", text: $officialRetirementAgeText)
                        .keyboardType(.numberPad)
                    Text("Hint: Official retirement age in Germany is currently 67 years.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(modeTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let parsedBY = Int(birthYearText.trimmingCharacters(in: .whitespacesAndNewlines))
                        let validBY: Int? = (parsedBY.flatMap { (1920...currentYear).contains($0) ? $0 : nil })
                        let parsedRet = Int(officialRetirementAgeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 67
                        let validRet = max(45, min(80, parsedRet))
                        onSave(trimmedName, validBY, validRet)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct SampleDataWarningBanner: View {
    let sampleCount: Int
    var body: some View {
        if sampleCount > 0 {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption.bold())
                    .foregroundStyle(AppTheme.warmAmber)
                Text("Sample / Dummy Data active (\(sampleCount) item(s)) — replace sample values with your own data.")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AppTheme.warmAmber.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AppTheme.warmAmber.opacity(0.45), lineWidth: 1)
            )
        }
    }
}

// MARK: - Reliable Left-Sweep-to-Delete Container with Confirmation Pop-Up
private struct IsSwipingLeftKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    var isSwipingLeft: Bool {
        get { self[IsSwipingLeftKey.self] }
        set { self[IsSwipingLeftKey.self] = newValue }
    }
}

struct SwipeToDeleteContainer<Content: View>: View {
    let entryTitle: String
    let cornerRadius: CGFloat
    let canDelete: Bool
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var offsetX: CGFloat = 0
    @State private var showConfirmDelete: Bool = false
    @State private var blockTapUntil: Date = .distantPast

    private let revealOffset: CGFloat = -84
    private let autoPromptThreshold: CGFloat = -96
    private let maxPull: CGFloat = -112

    init(
        entryTitle: String,
        cornerRadius: CGFloat,
        canDelete: Bool = true,
        onDelete: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.entryTitle = entryTitle
        self.cornerRadius = cornerRadius
        self.canDelete = canDelete
        self.onDelete = onDelete
        self.content = content
    }

    private var isSwipedOpen: Bool {
        canDelete && offsetX < -2
    }

    private var shouldSuppressTap: Bool {
        canDelete && (isSwipedOpen || Date() < blockTapUntil)
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            if isSwipedOpen {
                Button {
                    showConfirmDelete = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash.fill")
                            .font(.subheadline.bold())
                        Text("Delete")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: 80)
                    .frame(maxHeight: .infinity)
                    .background(
                        Color.red,
                        in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
            }

            content()
                .offset(x: canDelete ? offsetX : 0)
                .allowsHitTesting(!isSwipedOpen)
                .environment(\.isSwipingLeft, shouldSuppressTap)
                .overlay {
                    if isSwipedOpen {
                        Color.clear
                            .contentShape(Rectangle())
                            .padding(.trailing, 82)
                            .onTapGesture {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    offsetX = 0
                                }
                            }
                    }
                }
                .simultaneousGesture(
                    canDelete ? DragGesture(minimumDistance: 14, coordinateSpace: .local)
                        .onChanged { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            guard abs(dx) > abs(dy) * 1.2 else { return }
                            blockTapUntil = Date().addingTimeInterval(0.45)
                            if dx < -6 {
                                offsetX = max(maxPull, dx)
                            } else if dx > 6 && offsetX < 0 {
                                offsetX = min(0, offsetX + dx)
                            }
                        }
                        .onEnded { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            let horizontalDominant = abs(dx) > abs(dy) * 1.1
                            blockTapUntil = Date().addingTimeInterval(0.45)
                            if horizontalDominant && (dx <= autoPromptThreshold || offsetX <= autoPromptThreshold) {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    offsetX = 0
                                }
                                showConfirmDelete = true
                            } else if horizontalDominant && (dx < -34 || offsetX < -34) {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    offsetX = revealOffset
                                }
                            } else {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    offsetX = 0
                                }
                            }
                        } : nil
                )
        }
        .alert("Are you sure you want to Delete the entry?", isPresented: $showConfirmDelete) {
            Button("Delete", role: .destructive) {
                offsetX = 0
                blockTapUntil = .distantPast
                onDelete()
            }
            Button("Cancel", role: .cancel) {
                withAnimation(.easeOut(duration: 0.18)) {
                    offsetX = 0
                }
                blockTapUntil = .distantPast
            }
        } message: {
            Text("Delete \"\(entryTitle)\"? This cannot be undone.")
        }
    }
}
