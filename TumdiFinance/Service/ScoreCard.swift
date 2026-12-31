import Foundation

/// One of the five scores: +1 speaks for buying, -1 against, 0 neither.
nonisolated struct Score: Identifiable, Sendable {
    var id: String { title }
    let title: String
    /// Nil when there is no data; such a score does not count.
    let points: Int?
    let reasons: [String]
}

nonisolated struct StockSplit: Sendable {
    let date: String
    let ratio: Double
}

nonisolated struct TrendRecord: Sendable {
    let similarMonths: Int
    let beatPct: Double
    let usualPct: Double
    let separateYears: Int
}

nonisolated enum ScoreCard {
    enum Verdict: String { case buy = "Buy lean", hold = "Hold", sell = "Sell lean", unknown = "Not enough data" }

    static func verdict(_ scores: [Score]) -> (Verdict, total: Int, counted: Int) {
        let points = scores.compactMap(\.points)
        let total = points.reduce(0, +)
        let verdict: Verdict = points.count < 3 ? .unknown : total >= 2 ? .buy : total <= -2 ? .sell : .hold
        return (verdict, total, points.count)
    }

    private static func percent(_ value: Double) -> String { String(format: "%+.1f%%", value) }

    // MARK: Trend

    /// Month-end closes keyed yyyymm, oldest first.
    static func monthEnds(_ bars: [PriceBar]) -> [(month: Int, close: Double)] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        var result: [(month: Int, close: Double)] = []
        for bar in bars {
            let parts = calendar.dateComponents([.year, .month], from: bar.date)
            let month = (parts.year ?? 0) * 100 + (parts.month ?? 0)
            if result.last?.month == month {
                result[result.count - 1].close = bar.close
            } else {
                result.append((month, bar.close))
            }
        }
        return result
    }

    /// Compares the share with the market in the past using only what was known each month.
    static func trend(stock: [(month: Int, close: Double)], market: [(month: Int, close: Double)])
        -> (score: Score, record: TrendRecord?) {
        let marketByMonth = Dictionary(market.map { ($0.month, $0.close) }, uniquingKeysWith: { _, last in last })

        func state(_ i: Int) -> (points: Int, aboveAverage: Double, ahead: Double)? {
            guard i >= 12,
                  let marketNow = marketByMonth[stock[i].month],
                  let marketBefore = marketByMonth[stock[i - 12].month] else { return nil }
            let average = stock[(i - 9)...i].reduce(0) { $0 + $1.close } / 10
            let above = (stock[i].close / average - 1) * 100
            let ahead = (stock[i].close / stock[i - 12].close - marketNow / marketBefore) * 100
            let points = above > 0 && ahead > 0 ? 1 : above <= 0 && ahead <= 0 ? -1 : 0
            return (points, above, ahead)
        }

        guard let now = state(stock.count - 1) else {
            return (Score(title: "Trend", points: nil, reasons: ["Needs at least a year of prices."]), nil)
        }
        let reasons = [
            "\(percent(now.aboveAverage)) against its 10-month average.",
            "\(percent(now.ahead)) against the S&P 500 over a year."
        ]

        var similar = 0, similarBeat = 0, all = 0, allBeat = 0
        var years: Set<Int> = []
        if stock.count > 25 {
            for i in 12..<(stock.count - 12) {
                guard let past = state(i),
                      let start = marketByMonth[stock[i].month],
                      let end = marketByMonth[stock[i + 12].month] else { continue }
                let beat = stock[i + 12].close / stock[i].close > end / start
                all += 1
                allBeat += beat ? 1 : 0
                if past.points == now.points {
                    similar += 1
                    similarBeat += beat ? 1 : 0
                    years.insert(stock[i].month / 100)
                }
            }
        }
        let record = similar >= 12
            ? TrendRecord(similarMonths: similar, beatPct: Double(similarBeat) / Double(similar) * 100,
                          usualPct: Double(allBeat) / Double(all) * 100, separateYears: years.count)
            : nil
        return (Score(title: "Trend", points: now.points, reasons: reasons), record)
    }

    // MARK: Business quality

    static func quality(_ accounts: CompanyAccounts) -> Score {
        guard let income = accounts.netIncome.last else {
            return Score(title: "Business quality", points: nil, reasons: ["No yearly accounts."])
        }
        var good = 0, bad = 0
        var reasons: [String] = []

        let revenue = accounts.revenue.suffix(4)
        if revenue.count == 4, let first = revenue.first, let last = revenue.last,
           first.value > 0, last.value > 0, last.end == income.end {
            let growth = (pow(last.value / first.value, 1.0 / 3) - 1) * 100
            reasons.append("Sales grew \(percent(growth)) a year over 3 years.")
            if growth > 5 { good += 1 } else if growth < 0 { bad += 1 }
        }
        if let sales = accounts.revenue.last(where: { $0.end == income.end }), sales.value > 0 {
            let margin = income.value / sales.value * 100
            reasons.append("Keeps \(String(format: "%.1f", margin))% of sales as profit.")
            if margin > 10 { good += 1 } else if margin < 0 { bad += 1 }
        }
        if let equity = accounts.equity.last(where: { $0.end == income.end }) {
            if equity.value <= 0 {
                reasons.append("Owes more than it owns.")
                bad += 1
            } else {
                let returnOnEquity = income.value / equity.value * 100
                reasons.append("Earns \(String(format: "%.0f", returnOnEquity))% a year on shareholders’ money.")
                if returnOnEquity > 15 { good += 1 } else if returnOnEquity < 0 { bad += 1 }
                if let debt = accounts.longTermDebt.last(where: { $0.end == income.end }) {
                    let ratio = debt.value / equity.value
                    reasons.append("Long-term debt is \(String(format: "%.1f", ratio)) times its equity.")
                    if ratio > 2 { bad += 1 }
                }
            }
        }
        guard !reasons.isEmpty else {
            return Score(title: "Business quality", points: nil, reasons: ["The accounts lack the figures needed."])
        }
        let points = bad >= 2 || (bad == 1 && good == 0) ? -1 : good >= 2 && bad == 0 ? 1 : 0
        reasons.append("Accounts for the year to \(income.end).")
        return Score(title: "Business quality", points: points, reasons: reasons)
    }

    // MARK: Valuation

    /// Restates an earnings-per-share figure for splits that happened after it was filed.
    static func adjusted(_ eps: YearValue, splits: [StockSplit]) -> Double {
        splits.filter { $0.date > eps.filed }.reduce(eps.value) { $0 / $1.ratio }
    }

    /// Price relative to yearly earnings, compared with the company's own past years.
    static func valuation(accounts: CompanyAccounts, closes: [(date: String, close: Double)],
                          splits: [StockSplit], currency: String) -> Score {
        func noScore(_ reason: String) -> Score { Score(title: "Valuation", points: nil, reasons: [reason]) }
        guard accounts.isUSReport, accounts.epsInDollars, currency == "USD" else {
            return noScore("Only worked out for US company reports in dollars.")
        }
        guard let latest = accounts.dilutedEPS.last, let price = closes.last?.close else {
            return noScore("No earnings per share in the accounts.")
        }
        // Figures from a company that stopped filing would mislead.
        if let today = closes.last?.date, AccountsService.days(from: latest.end, to: today) > 500 {
            return noScore("The latest earnings are too old, to \(latest.end).")
        }
        let earnings = adjusted(latest, splits: splits)
        guard earnings > 0 else {
            return Score(title: "Valuation", points: -1, reasons: ["The company made a loss in the year to \(latest.end)."])
        }
        let now = price / earnings
        let past: [Double] = accounts.dilutedEPS.dropLast().suffix(10).compactMap { year in
            let value = adjusted(year, splits: splits)
            guard value > 0, let close = closes.last(where: { $0.date <= year.end }),
                  AccountsService.days(from: close.date, to: year.end) < 10 else { return nil }
            return close.close / value
        }.sorted()
        guard past.count >= 5 else { return noScore("Price is \(String(format: "%.0f", now)) times earnings; too few past years to compare.") }
        let middle = past[past.count / 2]
        let points = now <= middle * 0.85 ? 1 : now >= middle * 1.2 ? -1 : 0
        return Score(title: "Valuation", points: points, reasons: [
            "Price is \(String(format: "%.1f", now)) times yearly earnings.",
            "Its middle value over \(past.count) past years was \(String(format: "%.1f", middle))."
        ])
    }

    // MARK: Fit

    /// Risk can only count against: a calm share is no reason to buy.
    static func fit(volatility: Double, marketVolatility: Double, worstFall: Double, sharePct: Double?) -> Score {
        let ratio = marketVolatility > 0 ? volatility / marketVolatility : 1
        var reasons = [
            "Swings \(String(format: "%.1f", ratio)) times as much as the S&P 500.",
            "Biggest fall in 5 years: \(String(format: "%.0f", worstFall))%."
        ]
        var tooMuch = ratio > 1.75
        if let sharePct {
            reasons.append("Your amount would be \(String(format: "%.0f", sharePct))% of your liquid wealth.")
            if sharePct > 10 { tooMuch = true }
        }
        return Score(title: "Fit for you", points: tooMuch ? -1 : 0, reasons: reasons)
    }

    // MARK: Climate

    /// Yahoo's sector and industry mapped to the 12 sectors of the outlook.
    static func outlookCode(sector: String, industry: String) -> String? {
        if PeerFinder.key(industry) == "automanufacturers" { return "Durbl" }
        let codes = [
            "technology": "BusEq", "healthcare": "Hlth", "financialservices": "Money", "realestate": "Money",
            "energy": "Enrgy", "utilities": "Utils", "consumerdefensive": "NoDur", "consumercyclical": "Shops",
            "communicationservices": "Telcm", "industrials": "Manuf", "basicmaterials": "Chems"
        ]
        return codes[PeerFinder.key(sector)]
    }

    static func climate(_ outlook: SectorOutlook?) -> Score {
        guard let outlook else {
            return Score(title: "Climate", points: nil, reasons: ["No sector outlook for this share."])
        }
        let points = outlook.lean == .buy ? 1 : outlook.lean == .sell ? -1 : 0
        return Score(title: "Climate", points: points, reasons: [
            "In \(outlook.cases) similar times its US sector beat the market \(outlook.beat) times.",
            "The usual rate is \(String(format: "%.0f", outlook.usualPct))%."
        ])
    }
}
