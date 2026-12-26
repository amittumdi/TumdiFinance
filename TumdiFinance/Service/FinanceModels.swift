import Foundation
import SwiftData
import SwiftUI
import UIKit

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
