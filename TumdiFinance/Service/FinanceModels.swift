import Foundation
import SwiftData
import SwiftUI
import UIKit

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

// MARK: - Amount Input
/// Parses money typed as 1000, 1.000, 1,000, 1.234,56, 1,234.56 or 1,00,000.
enum AmountParser {
    static func parse(_ text: String) -> Double? {
        var s = text.filter { !$0.isWhitespace && !"€₹'’".contains($0) }
        guard !s.isEmpty, s.allSatisfy({ "0123456789.,".contains($0) }) else { return nil }
        let dot = s.lastIndex(of: ".")
        let comma = s.lastIndex(of: ",")
        var decimalMark: Character? = nil
        if let d = dot, let c = comma {
            decimalMark = d > c ? "." : ","
        } else if dot != nil || comma != nil {
            let mark: Character = dot != nil ? "." : ","
            let parts = s.split(separator: mark, omittingEmptySubsequences: false)
            // One separator followed by exactly three digits means thousands.
            let isGrouping = parts.count > 2 ||
                (parts[1].count == 3 && (1...3).contains(parts[0].count) && parts[0] != "0")
            if !isGrouping { decimalMark = mark }
        }
        if let mark = decimalMark {
            guard s.filter({ $0 == mark }).count == 1 else { return nil }
            s.removeAll { ($0 == "." || $0 == ",") && $0 != mark }
            s = s.replacingOccurrences(of: ",", with: ".")
        } else {
            s.removeAll { $0 == "." || $0 == "," }
        }
        return Double(s)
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

    static func investmentSyncTarget(in categories: [CategoryDefinition]) -> UUID? {
        categories.first(where: { $0.isInvestmentCategory })?.id
    }

    static func houseSyncTarget(in categories: [CategoryDefinition]) -> UUID? {
        let others = categories.filter { !$0.isInvestmentCategory }
        let exact = others.first { $0.name.lowercased().contains("house expense") }
        let related = others.first { c in ["house", "home", "housing"].contains { c.name.lowercased().contains($0) } }
        return (exact ?? related ?? others.first)?.id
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
        return min(activeMonthlyEMI_EUR, currentRemainingBalanceEUR * monthlyRate)
    }

    /// Current monthly principal / amortization portion (Tilgungsanteil)
    var currentMonthlyPrincipalEUR: Double {
        min(max(0, activeMonthlyEMI_EUR - currentMonthlyInterestEUR), currentRemainingBalanceEUR)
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
        isHouseCredit ? 0 : activeMonthlyEMI_EUR
    }

    /// The instalment still being paid: zero once the loan is paid off.
    var activeMonthlyEMI_EUR: Double {
        currentRemainingBalanceEUR > 0.01 ? monthlyEMI_EUR : 0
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
            let last = schedule.last?.remainingBalance ?? principalEUR
            // A small rounding remainder is settled with the final instalment.
            return isFullyAmortizing && last <= monthlyEMI_EUR ? 0 : last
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
        var createdFirstProfile = false
        if let first = existingProfiles.first {
            primaryProfile = first
        } else {
            let created = UserProfile(name: "Amit", birthYear: 1985, officialRetirementAge: 67)
            context.insert(created)
            existingProfiles = [created]
            primaryProfile = created
            createdFirstProfile = true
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

        let seededKey = "TumdiFinance_DidSeedSample"
        if createdFirstProfile && !UserDefaults.standard.bool(forKey: seededKey) {
            ensureSampleDataIfEmpty(for: primaryProfile.id, context: context)
        }
        UserDefaults.standard.set(true, forKey: seededKey)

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
        ((try? context.fetch(FetchDescriptor<NetWorthSnapshot>())) ?? []).filter { $0.profileId == profileId }.forEach { context.delete($0) }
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
    static let slateBlue = Color(hex: "#121212") ?? .primary
    static let warmAmber = Color(hex: "#C89B6E") ?? .orange
    static let espresso = Color(hex: "#040505") ?? .primary
    static let bronze = Color(hex: "#946B4E") ?? .brown
    static let iceGray = Color(hex: "#FCEEDE") ?? Color(.systemGroupedBackground)
    static let mistBlue = Color(hex: "#E8D7C3") ?? Color(.secondarySystemFill)
    static let coolMuted = Color(hex: "#5C5650") ?? .secondary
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
                .font(.caption.weight(.heavy))
                .foregroundStyle(SleekBluePalette.darkBlueInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    ZStack {
                        Capsule().fill(Color.white)
                        Capsule().fill(SleekBluePalette.softSkyTint)
                    }
                )
                .overlay(
                    Capsule().stroke(SleekBluePalette.pureWhite.opacity(0.75), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Currency: \(currency.rawValue). Tap to switch currency")
    }
}
// MARK: - Local JSON Backup / Restore DTOs
enum LocalBackupManager {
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


// MARK: - MP Logo Theme Engine (Warm Cream #FCEEDE + Obsidian Charcoal #040505, Light-Only)
struct GlassTabSpec {
    let index: Int
    let title: String
    let mainHex: String
    let gradientBgHex: String

    // Derived directly from MP Logo (#FCEEDE cream tile + #040505 charcoal tile)
    static let all: [GlassTabSpec] = [
        .init(index: 0, title: "Overview",    mainHex: "#040505", gradientBgHex: "#FCEEDE"),
        .init(index: 1, title: "Monthly",     mainHex: "#121212", gradientBgHex: "#FFF9F2"),
        .init(index: 2, title: "Indices",     mainHex: "#040505", gradientBgHex: "#FCEEDE"),
        .init(index: 3, title: "Analysis AI", mainHex: "#121212", gradientBgHex: "#FFF9F2"),
        .init(index: 4, title: "Retire",      mainHex: "#040505", gradientBgHex: "#FCEEDE"),
        .init(index: 5, title: "Credits",     mainHex: "#121212", gradientBgHex: "#FFF9F2")
    ]

    static func spec(forTab index: Int) -> GlassTabSpec {
        all.first(where: { $0.index == index }) ?? all[0]
    }
}

enum SleekBluePalette {
    // Palette matched to the MP Logo: Warm Cream (#FCEEDE), Pure White (#FFFFFF), and Obsidian Ink (#040505)
    static let pureWhite = Color.white
    static let crispIceBlue = Color(red: 1.00, green: 0.976, blue: 0.949)     // #FFF9F2 (Soft Cream Inset)
    static let softSkyTint = Color(red: 0.988, green: 0.933, blue: 0.871)     // #FCEEDE (MP Logo Cream)
    static let borderBlue = Color(red: 0.910, green: 0.843, blue: 0.765)      // #E8D7C3 (Warm Cream Border)
    static let royalBlue = Color(red: 0.016, green: 0.020, blue: 0.020)      // #040505 (MP Logo Charcoal/Black)
    static let azureBlue = Color(red: 0.118, green: 0.118, blue: 0.125)      // #1E1E20 (Deep Charcoal Accent)
    static let darkBlueInk = Color(red: 0.016, green: 0.020, blue: 0.020)    // #040505 (Primary Logo Ink)
    static let navyMutedInk = Color(red: 0.361, green: 0.337, blue: 0.314)   // #5C5650 (Warm Charcoal Muted Ink)
    static let positiveGreen = Color(red: 48.0/255.0, green: 153.0/255.0, blue: 115.0/255.0) // #309973 (Unified Darker Green)
    static let negativeRed = Color(red: 185.0/255.0, green: 28.0/255.0, blue: 28.0/255.0)    // #B91C1C (Unified Darker Red)
}

struct GlassThemeEngine {
    let mainHex: String
    let gradientBgHex: String
    let colorScheme: ColorScheme

    var mainColor: Color { Color(hex: mainHex) ?? SleekBluePalette.royalBlue }
    var gradientColor: Color { Color(hex: gradientBgHex) ?? SleekBluePalette.softSkyTint }

    var isDark: Bool { false }

    // Crisp White & Blue surfaces (no heavy blur/shadow lag)
    var glassFill: Color { SleekBluePalette.pureWhite }
    var heroGlassFill: Color { SleekBluePalette.pureWhite }
    var insetGlassFill: Color { SleekBluePalette.crispIceBlue }

    // Dark Blue inks so text and numbers are always sharp and legible on White/Blue
    var heroPrimaryInk: Color { SleekBluePalette.darkBlueInk }
    var heroSecondaryInk: Color { SleekBluePalette.darkBlueInk }
    var heroMutedInk: Color { SleekBluePalette.navyMutedInk }
    var heroDividerColor: Color { SleekBluePalette.borderBlue }

    var accentBadgeBg: Color { SleekBluePalette.softSkyTint }
    var accentBadgeInk: Color { SleekBluePalette.darkBlueInk }

    var glassBorder: LinearGradient {
        LinearGradient(
            colors: [SleekBluePalette.borderBlue, mainColor.opacity(0.35)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var insetBorder: LinearGradient {
        LinearGradient(
            colors: [SleekBluePalette.borderBlue.opacity(0.85), SleekBluePalette.softSkyTint],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var primaryInk: Color { SleekBluePalette.darkBlueInk }
    var secondaryInk: Color { SleekBluePalette.navyMutedInk }
    var accentInk: Color { SleekBluePalette.pureWhite }

    var ambientGlassGradient: LinearGradient {
        LinearGradient(
            colors: [
                SleekBluePalette.crispIceBlue,
                SleekBluePalette.pureWhite,
                SleekBluePalette.softSkyTint
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var heroGlassGradient: LinearGradient {
        LinearGradient(
            colors: [
                SleekBluePalette.pureWhite,
                SleekBluePalette.crispIceBlue,
                SleekBluePalette.softSkyTint
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct GlassPanelModifier: ViewModifier {
    let theme: GlassThemeEngine
    var cornerRadius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .background(
                SleekBluePalette.pureWhite,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(SleekBluePalette.borderBlue, lineWidth: 1)
            )
    }
}

struct GlassHeroModifier: ViewModifier {
    let theme: GlassThemeEngine
    var cornerRadius: CGFloat = 22

    func body(content: Content) -> some View {
        content
            .background(
                theme.heroGlassGradient,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(theme.mainColor.opacity(0.32), lineWidth: 1.2)
            )
    }
}

struct GlassInsetModifier: ViewModifier {
    let theme: GlassThemeEngine
    var cornerRadius: CGFloat = 12

    func body(content: Content) -> some View {
        content
            .background(
                SleekBluePalette.crispIceBlue,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(SleekBluePalette.borderBlue.opacity(0.7), lineWidth: 0.8)
            )
    }
}

extension View {
    func glassPanel(theme: GlassThemeEngine, cornerRadius: CGFloat = 20) -> some View {
        modifier(GlassPanelModifier(theme: theme, cornerRadius: cornerRadius))
    }

    func glassHero(theme: GlassThemeEngine, cornerRadius: CGFloat = 22) -> some View {
        modifier(GlassHeroModifier(theme: theme, cornerRadius: cornerRadius))
    }

    func glassInset(theme: GlassThemeEngine, cornerRadius: CGFloat = 12) -> some View {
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

    private var rawProfileName: String {
        let trimmed = activeProfile?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Profile" : trimmed
    }

    private var displayProfileName: String {
        let name = rawProfileName
        if name.count > 4 {
            return String(name.prefix(4)) + "..."
        }
        return name
    }

    var body: some View {
        Button {
            showManager = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.subheadline.weight(.bold))
                Text(displayProfileName)
                    .font(.caption.weight(.heavy))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(SleekBluePalette.darkBlueInk)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                ZStack {
                    Capsule().fill(Color.white)
                    Capsule().fill(SleekBluePalette.softSkyTint)
                }
            )
            .overlay(
                Capsule().stroke(SleekBluePalette.pureWhite.opacity(0.75), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Active profile: \(rawProfileName)")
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
    @State private var profilePendingDelete: UserProfile?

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
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Delete") { profilePendingDelete = profile }
                                    .tint(.red)
                            }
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
            .alert(
                "Delete Profile?",
                isPresented: Binding(
                    get: { profilePendingDelete != nil },
                    set: { if !$0 { profilePendingDelete = nil } }
                ),
                presenting: profilePendingDelete
            ) { profile in
                Button("Delete", role: .destructive) { deleteProfile(profile) }
                Button("Cancel", role: .cancel) { }
            } message: { profile in
                Text("This permanently deletes '\(profile.name)' and all of its financial data.")
            }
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

    private func deleteProfile(_ p: UserProfile) {
        let wasActive = (p.id == currentActiveID)
        let next = profiles.first(where: { $0.id != p.id })
        LaunchDummySeedData.deleteAllData(for: p.id, context: context)
        context.delete(p)
        if wasActive { activeProfileID = next?.id.uuidString ?? "" }
        try? context.save()
        profilePendingDelete = nil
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

struct ToolbarIconPill: View {
    let systemImage: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SleekBluePalette.darkBlueInk)
                .frame(width: 30, height: 30)
                .background(
                    ZStack {
                        Circle().fill(Color.white)
                        Circle().fill(SleekBluePalette.softSkyTint)
                    }
                )
                .overlay(
                    Circle().stroke(SleekBluePalette.pureWhite.opacity(0.75), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Dynamic Bottom Tab Selection Appearance (MP Two-Color Palette)
enum DynamicTabBarStyle {
    struct TabPalette {
        let index: Int
        let selectedColor: Color
        let unselectedColor: Color
        let selectedUIColor: UIColor
        let unselectedUIColor: UIColor
        let barTintUIColor: UIColor
    }

    // Strictly two colors matching the MP palette: Obsidian (#040505) & Warm Cream (#FCEEDE / #FFF9F2)
    private static let creamBase = Color(red: 1.00, green: 0.976, blue: 0.949) // #FFF9F2
    private static let warmCream = Color(red: 0.988, green: 0.933, blue: 0.871) // #FCEEDE
    private static let obsidian  = Color(red: 0.016, green: 0.020, blue: 0.020) // #040505
    private static let mutedInk  = Color(red: 0.361, green: 0.337, blue: 0.314) // #5C5650

    private static let creamBaseUI = UIColor(red: 1.00, green: 0.976, blue: 0.949, alpha: 1.0)
    private static let warmCreamUI = UIColor(red: 0.988, green: 0.933, blue: 0.871, alpha: 1.0)
    private static let obsidianUI  = UIColor(red: 0.016, green: 0.020, blue: 0.020, alpha: 1.0)
    private static let mutedInkUI  = UIColor(red: 0.361, green: 0.337, blue: 0.314, alpha: 1.0)

    static func palette(forTab index: Int) -> TabPalette {
        // Selected tab lens/icon/label stays unified in Obsidian (#040505), unselected stays muted warm ink (#5C5650),
        // alternating subtly between Soft Cream (#FFF9F2) and Warm Cream (#FCEEDE) bar surface.
        let useWarmSurface = (index % 2 == 1)
        return TabPalette(
            index: index,
            selectedColor: obsidian,
            unselectedColor: mutedInk,
            selectedUIColor: obsidianUI,
            unselectedUIColor: mutedInkUI,
            barTintUIColor: useWarmSurface ? warmCreamUI : creamBaseUI
        )
    }
}
