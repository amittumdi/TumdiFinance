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
    static func format(_ eurAmount: Double, currency: AppCurrency, eurToInr: Double = 98.50, decimals: Int = 2) -> String {
        let value = currency == .eur ? eurAmount : eurAmount * eurToInr
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency.rawValue
        formatter.currencySymbol = currency.symbol
        formatter.maximumFractionDigits = decimals
        formatter.minimumFractionDigits = decimals
        formatter.locale = Locale(identifier: currency == .eur ? "de_DE" : "en_IN")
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
        case .monthly: return "1:1 / mo"
        case .quarterly: return "÷3 / mo"
        case .halfYearly: return "÷6 / mo"
        case .yearly: return "÷12 / mo"
        case .oneTime: return "One-Time"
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
        "dumbbell.fill", "gamecontroller.fill", "book.fill", "bag.fill", "wrench.and.screwdriver.fill"
    ]

    static let colorHexes: [String] = [
        "#2563EB", "#16A34A", "#EA580C", "#9333EA", "#E11D48",
        "#0D9488", "#4F46E5", "#D97706", "#0891B2", "#64748B"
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
    var name: String
    var symbolName: String
    var colorHex: String
    var isInvestmentCategory: Bool
    var sortOrder: Int

    init(
        id: UUID = UUID(),
        name: String,
        symbolName: String,
        colorHex: String = "#2563EB",
        isInvestmentCategory: Bool = false,
        sortOrder: Int = 0
    ) {
        self.id = id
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
    var title: String
    var sourceGroup: String // "Salary", "Govt. Subsidies / Kindergeld", "Other Inflow"
    var monthlyAmountEUR: Double

    init(id: UUID = UUID(), title: String, sourceGroup: String = "Salary", monthlyAmountEUR: Double) {
        self.id = id
        self.title = title
        self.sourceGroup = sourceGroup
        self.monthlyAmountEUR = monthlyAmountEUR
    }
}

@Model
final class ExpenseItem {
    @Attribute(.unique) var id: UUID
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
        title: String,
        categoryId: UUID,
        categoryNameSnapshot: String,
        monthlyAmountEUR: Double,
        isRecurring: Bool = true,
        frequencyRaw: String = ExpenseFrequency.monthly.rawValue,
        note: String = ""
    ) {
        self.id = id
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

    var amortizationSchedule: [AmortizationRow] {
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
final class WealthPillar {
    @Attribute(.unique) var id: UUID
    var name: String
    var category: String
    var taxBucket: String = "Taxable" // "Taxable", "Tax-Advantaged / Locked", "Real Estate / Equity"
    var currentValueEUR: Double
    var projected2030EUR: Double

    init(
        id: UUID = UUID(),
        name: String,
        category: String,
        taxBucket: String = "Taxable",
        currentValueEUR: Double,
        projected2030EUR: Double
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.taxBucket = taxBucket
        self.currentValueEUR = currentValueEUR
        self.projected2030EUR = projected2030EUR
    }
}

// MARK: - Launch Seed Data (Dummy Values Only — No Personal Data)
enum LaunchDummySeedData {
    static func populateIfNeeded(context: ModelContext) {
        let existingCategories = (try? context.fetchCount(FetchDescriptor<CategoryDefinition>())) ?? 0
        if existingCategories == 0 {
            let catInvestments = CategoryDefinition(
                name: "Monthly Investments",
                symbolName: "chart.line.uptrend.xyaxis",
                colorHex: "#16A34A",
                isInvestmentCategory: true,
                sortOrder: 0
            )
            let catHouse = CategoryDefinition(
                name: "House Expenses / Interest Cost",
                symbolName: "house.fill",
                colorHex: "#2563EB",
                sortOrder: 1
            )
            let catCar = CategoryDefinition(
                name: "Car Expenses",
                symbolName: "car.fill",
                colorHex: "#9333EA",
                sortOrder: 2
            )
            let catSubscriptions = CategoryDefinition(
                name: "Monthly Subscriptions",
                symbolName: "repeat.circle.fill",
                colorHex: "#0891B2",
                sortOrder: 3
            )
            let catInsurance = CategoryDefinition(
                name: "Insurances",
                symbolName: "shield.checkered",
                colorHex: "#4F46E5",
                sortOrder: 4
            )
            let catHolidays = CategoryDefinition(
                name: "Holidays",
                symbolName: "airplane",
                colorHex: "#E11D48",
                sortOrder: 5
            )
            let catOther = CategoryDefinition(
                name: "Other Expenses",
                symbolName: "cart.fill",
                colorHex: "#EA580C",
                sortOrder: 6
            )

            for c in [catInvestments, catHouse, catCar, catSubscriptions, catInsurance, catHolidays, catOther] {
                context.insert(c)
            }

            // Dummy Monthly Inflows
            context.insert(IncomeItem(title: "Primary Salary (Sample)", sourceGroup: "Salary", monthlyAmountEUR: 4200.00))
            context.insert(IncomeItem(title: "Partner Salary (Sample)", sourceGroup: "Salary", monthlyAmountEUR: 3600.00))
            context.insert(IncomeItem(title: "Govt. Subsidies / Kindergeld (Sample)", sourceGroup: "Govt. Subsidies / Kindergeld", monthlyAmountEUR: 259.00))

            // Dummy Monthly Outflows
            let dummyExpenses: [(String, CategoryDefinition, Double, ExpenseFrequency, String)] = [
                ("iShares Core MSCI World UCITS ETF (Sample)", catInvestments, 1000.00, .monthly, "ETF"),
                ("Vanguard FTSE All-World UCITS ETF (Sample)", catInvestments, 500.00, .monthly, "ETF"),
                ("Xetra-Gold ETC (Sample)", catInvestments, 250.00, .monthly, "Gold ETC"),
                ("Utility Bills — Electricity, Heating & Water (Sample)", catHouse, 240.00, .monthly, "Utilities"),
                ("Fuel, Insurance & Maintenance (Sample)", catCar, 220.00, .monthly, "Auto"),
                ("Streaming, Cloud & Software Subscriptions (Sample)", catSubscriptions, 65.00, .monthly, "Subscriptions"),
                ("Health, Liability & Household Insurances (Sample)", catInsurance, 190.00, .monthly, "Insurance"),
                ("Holiday & Travel Savings (Sample)", catHolidays, 300.00, .monthly, "Travel"),
                ("Groceries & Everyday Other Expenses (Sample)", catOther, 680.00, .monthly, "General")
            ]

            for (title, cat, amt, freq, note) in dummyExpenses {
                context.insert(
                    ExpenseItem(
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
        } else {
            if let existingCats = try? context.fetch(FetchDescriptor<CategoryDefinition>()) {
                for cat in existingCats where cat.name == "Monthly ETF & Gold Investments" || cat.name == "Monthly ETF & Gold Inv." {
                    cat.name = "Monthly Investments"
                }
            }
        }

        let existingLoans = (try? context.fetchCount(FetchDescriptor<LoanItem>())) ?? 0
        if existingLoans == 0 {
            let carStart = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 1)) ?? .now
            context.insert(
                LoanItem(
                    name: "Sample Car Loan",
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
                    name: "Sample Home Mortgage",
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
        }

        let existingPillars = (try? context.fetchCount(FetchDescriptor<WealthPillar>())) ?? 0
        if existingPillars == 0 {
            context.insert(WealthPillar(name: "Real Estate (Sample)", category: "Real Estate", currentValueEUR: 500000.00, projected2030EUR: 560000.00))
            context.insert(WealthPillar(name: "Global ETFs & Gold ETCs (Sample)", category: "ETFs", currentValueEUR: 180000.00, projected2030EUR: 250000.00))
            context.insert(WealthPillar(name: "Pension & Retirement Plan (Sample)", category: "Pension", currentValueEUR: 95000.00, projected2030EUR: 140000.00))
            context.insert(WealthPillar(name: "Cash & Reserves (Sample)", category: "Cash", currentValueEUR: 45000.00, projected2030EUR: 50000.00))
        }

        try? context.save()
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
        .tint(Color.accentColor.opacity(0.16))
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
            context.insert(CategoryDefinition(id: c.id, name: c.name, symbolName: c.symbolName, colorHex: c.colorHex, isInvestmentCategory: c.isInvestmentCategory, sortOrder: c.sortOrder))
        }
        for i in dto.incomes {
            context.insert(IncomeItem(id: i.id, title: i.title, sourceGroup: i.sourceGroup, monthlyAmountEUR: i.monthlyAmountEUR))
        }
        for e in dto.expenses {
            let resolvedFreq = e.frequencyRaw ?? (e.isRecurring ? ExpenseFrequency.monthly.rawValue : ExpenseFrequency.oneTime.rawValue)
            context.insert(ExpenseItem(id: e.id, title: e.title, categoryId: e.categoryId, categoryNameSnapshot: e.categoryNameSnapshot, monthlyAmountEUR: e.monthlyAmountEUR, isRecurring: e.isRecurring, frequencyRaw: resolvedFreq, note: e.note))
        }
        for l in dto.loans {
            context.insert(LoanItem(id: l.id, name: l.name, instituteName: l.instituteName, purposeRaw: l.purposeRaw, principalEUR: l.principalEUR, annualInterestRate: l.annualInterestRate, monthlyEMI_EUR: l.monthlyEMI_EUR, startDate: l.startDate, durationMonths: l.durationMonths, isFullyAmortizing: l.isFullyAmortizing, fixedInterestYears: l.fixedInterestYears, annualSondertilgungEUR: l.annualSondertilgungEUR, postFixedRefinanceRate: l.postFixedRefinanceRate))
        }
        for p in dto.pillars {
            context.insert(WealthPillar(id: p.id, name: p.name, category: p.category, taxBucket: p.taxBucket, currentValueEUR: p.currentValueEUR, projected2030EUR: p.projected2030EUR))
        }
        try? context.save()
        return true
    }
}
