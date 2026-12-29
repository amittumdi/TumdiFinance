import Foundation

/// A past fall of the S&P 500 (price index, daily closes, rounded).
nonisolated struct MarketCrash: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let dropPct: Double
    let monthsDown: Int
    let monthsToRecover: Int

    var totalMonths: Int { monthsDown + monthsToRecover }
}

nonisolated enum CrashTiming: String, CaseIterable, Identifiable, Sendable {
    case today = "Today"
    case atRetirement = "Just before I retire"
    var id: String { rawValue }
}

nonisolated struct CrashImpact: Sendable {
    let lowestValueEUR: Double
    let valueAtRetirementEUR: Double
    let coveredPct: Double
    let requiredMonthlyEUR: Double
    let recoveredByRetirement: Bool
}

nonisolated enum CrashHistory {
    /// The falls of roughly 19% or more of the past 50 years, newest first.
    static let all: [MarketCrash] = [
        MarketCrash(id: "2025", name: "2025 tariff shock", dropPct: 18.9, monthsDown: 2, monthsToRecover: 3),
        MarketCrash(id: "2022", name: "2022 rate rises", dropPct: 25.4, monthsDown: 9, monthsToRecover: 15),
        MarketCrash(id: "2020", name: "2020 COVID crash", dropPct: 33.9, monthsDown: 1, monthsToRecover: 5),
        MarketCrash(id: "2018", name: "2018 year-end sell-off", dropPct: 19.8, monthsDown: 3, monthsToRecover: 4),
        MarketCrash(id: "2011", name: "2011 euro debt crisis", dropPct: 19.4, monthsDown: 5, monthsToRecover: 5),
        MarketCrash(id: "2007", name: "2007–09 financial crisis", dropPct: 56.8, monthsDown: 17, monthsToRecover: 49),
        MarketCrash(id: "2000", name: "2000–02 dot-com bust", dropPct: 49.1, monthsDown: 31, monthsToRecover: 56),
        MarketCrash(id: "1998", name: "1998 Russia and LTCM", dropPct: 19.3, monthsDown: 2, monthsToRecover: 3),
        MarketCrash(id: "1990", name: "1990 Gulf War", dropPct: 19.9, monthsDown: 3, monthsToRecover: 4),
        MarketCrash(id: "1987", name: "1987 Black Monday", dropPct: 33.5, monthsDown: 3, monthsToRecover: 20),
        MarketCrash(id: "1980", name: "1980–82 recession", dropPct: 27.1, monthsDown: 20, monthsToRecover: 3)
    ]

    /// Today: the crash then recovers as long as it did historically, with no net growth meanwhile.
    /// Before retirement: there is no time left to recover.
    static func impact(
        of crash: MarketCrash, timing: CrashTiming, sharesPct: Double,
        liquidEUR: Double, requiredCorpusEUR: Double, yearsToRetire: Double, preReturnPct: Double
    ) -> CrashImpact {
        let factor = 1 - crash.dropPct / 100 * min(max(sharesPct, 0), 100) / 100
        let growth = 1 + preReturnPct / 100
        let lowest: Double
        let atRetirement: Double
        let recovered: Bool

        switch timing {
        case .today:
            lowest = liquidEUR * factor
            let yearsLost = Double(crash.totalMonths) / 12
            recovered = yearsLost <= yearsToRetire
            atRetirement = recovered ? liquidEUR * pow(growth, yearsToRetire - yearsLost) : lowest
        case .atRetirement:
            let projected = liquidEUR * pow(growth, yearsToRetire)
            lowest = projected * factor
            atRetirement = lowest
            recovered = false
        }

        let gap = max(0, requiredCorpusEUR - atRetirement)
        let months = max(1, yearsToRetire * 12)
        let rate = preReturnPct / 1200
        let monthly = rate <= 0.00001 ? gap / months : gap * rate / (pow(1 + rate, months) - 1)
        let covered = requiredCorpusEUR > 0 ? min(100, atRetirement / requiredCorpusEUR * 100) : 100
        return CrashImpact(lowestValueEUR: lowest, valueAtRetirementEUR: atRetirement,
                           coveredPct: covered, requiredMonthlyEUR: monthly,
                           recoveredByRetirement: recovered)
    }
}
