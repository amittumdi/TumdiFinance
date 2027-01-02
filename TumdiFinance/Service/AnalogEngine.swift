import Foundation

nonisolated enum Lean: Int, Codable, Sendable {
    case buy, unclear, sell
}

nonisolated struct SectorOutlook: Identifiable, Codable, Sendable {
    var id: String { code }
    let code: String
    let lean: Lean
    /// Similar times in which the sector beat the market over the next year.
    let beat: Int
    let cases: Int
    /// How often it beat the market over all of history.
    let usualPct: Double
    let medianReturnPct: Double
    let lowReturnPct: Double
    let highReturnPct: Double
}

nonisolated struct TrackRecord: Codable, Sendable {
    var right = 0
    var total = 0
    /// What the same calls would have scored by the usual odds alone.
    var usualSum = 0.0

    var rightPct: Double { total > 0 ? Double(right) / Double(total) * 100 : 0 }
    var usualPct: Double { total > 0 ? usualSum / Double(total) * 100 : 0 }
}

nonisolated struct OutlookReport: Codable, Sendable {
    let asOfMonth: Int
    let marketYearPct: Double
    let swingPct: Double
    let ratePct: Double
    let rateChangePoints: Double
    let inflationPct: Double
    let oilChangePct: Double
    let similarMonths: [Int]
    let sectors: [SectorOutlook]
    let buyRecord: TrackRecord
    let sellRecord: TrackRecord
    let firstTestYear: Int
    let lastTestYear: Int
    /// Nil when there is too little data to train the model.
    let model: ModelView?
    var local: [CountryFigure] = []
    var missing: [String] = []
}

/// Finds past months whose conditions looked like a given month and reports what sectors did next.
/// Every calculation for a month uses only what was known in that month.
nonisolated struct AnalogEngine {
    static let horizon = 12
    static let neighbours = 20
    static let minimumGap = 12
    static let edge = 0.15

    private let history: MarketHistory
    /// Conditions by position in history.months; nil where data is missing.
    private let conditions: [[Double]?]
    private let marketGrowth: [Double]
    private let sectorGrowth: [[Double]]

    init(history: MarketHistory) {
        self.history = history
        let count = history.months.count

        var market = [1.0]
        for value in history.marketReturns { market.append(market[market.count - 1] * (1 + value)) }
        marketGrowth = market

        var sectors = [Array(repeating: 1.0, count: history.sectorCodes.count)]
        for row in history.sectorReturns {
            sectors.append(zip(sectors[sectors.count - 1], row).map { $0 * (1 + $1) })
        }
        sectorGrowth = sectors

        // A month that is not published yet, or was skipped, takes the last known value.
        func known(_ series: [Int: Double], _ month: Int) -> Double? {
            for back in 0...3 {
                if let value = series[AnalogEngine.shift(month, by: -back)] { return value }
            }
            return nil
        }

        var result: [[Double]?] = Array(repeating: nil, count: count)
        for i in 23..<max(count, 23) {
            let month = history.months[i]
            guard let oilNow = known(history.oilPrices, month),
                  let oilBefore = known(history.oilPrices, AnalogEngine.shift(month, by: -12))
            else { continue }
            // With no price data at all, inflation is left neutral so that it does not sway the comparison.
            var inflation = 0.0
            if !history.consumerPrices.isEmpty {
                guard let priceNow = known(history.consumerPrices, AnalogEngine.shift(month, by: -1)),
                      let priceBefore = known(history.consumerPrices, AnalogEngine.shift(month, by: -13))
                else { continue }
                inflation = priceNow / priceBefore - 1
            }
            let year = Array(history.marketReturns[(i - 11)...i])
            let mean = year.reduce(0, +) / 12
            let swing = sqrt(year.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / 11) * sqrt(12)
            let momentum = year.reduce(1) { $0 * (1 + $1) } - 1
            let rate = history.riskFreeReturns[(i - 11)...i].reduce(0, +)
            let earlierRate = history.riskFreeReturns[(i - 23)...(i - 12)].reduce(0, +)
            result[i] = [momentum, swing, rate, rate - earlierRate,
                         inflation, oilNow / oilBefore - 1]
        }
        conditions = result
    }

    static func shift(_ month: Int, by offset: Int) -> Int {
        let total = (month / 100) * 12 + month % 100 - 1 + offset
        return (total / 12) * 100 + total % 12 + 1
    }

    private func marketForward(_ i: Int) -> Double {
        marketGrowth[i + 1 + Self.horizon] / marketGrowth[i + 1] - 1
    }

    private func sectorForward(_ i: Int, _ sector: Int) -> Double {
        sectorGrowth[i + 1 + Self.horizon][sector] / sectorGrowth[i + 1][sector] - 1
    }

    /// The closest past months, at least a year apart, and every month they were picked from.
    private func similar(to now: Int) -> (chosen: [Int], candidates: [Int]) {
        guard let today = conditions[now] else { return ([], []) }
        let past = (0...now).filter { conditions[$0] != nil }
        let size = Double(past.count)
        var mean = Array(repeating: 0.0, count: today.count)
        var spread = Array(repeating: 0.0, count: today.count)
        for i in past {
            for (j, value) in (conditions[i] ?? []).enumerated() { mean[j] += value / size }
        }
        for i in past {
            for (j, value) in (conditions[i] ?? []).enumerated() { spread[j] += (value - mean[j]) * (value - mean[j]) / size }
        }
        for j in spread.indices { spread[j] = spread[j] > 0 ? sqrt(spread[j]) : 1 }

        // Only months whose following year had already happened.
        let candidates = past.filter { $0 + Self.horizon <= now }
        let ranked = candidates.map { i -> (index: Int, distance: Double) in
            var distance = 0.0
            for (j, value) in (conditions[i] ?? []).enumerated() {
                let difference = (value - today[j]) / spread[j]
                distance += difference * difference
            }
            return (i, distance)
        }.sorted { $0.distance < $1.distance }

        var chosen: [Int] = []
        for item in ranked {
            if chosen.allSatisfy({ abs($0 - item.index) >= Self.minimumGap }) {
                chosen.append(item.index)
                if chosen.count == Self.neighbours { break }
            }
        }
        return (chosen, candidates)
    }

    private func outlook(sector: Int, chosen: [Int], candidates: [Int]) -> SectorOutlook {
        let excess = chosen.map { sectorForward($0, sector) - marketForward($0) }.sorted()
        let beat = excess.filter { $0 > 0 }.count
        let usual = Double(candidates.filter { sectorForward($0, sector) > marketForward($0) }.count)
            / Double(candidates.count)
        let share = Double(beat) / Double(chosen.count)
        let median = excess[excess.count / 2]
        let lean: Lean = share - usual >= Self.edge && median > 0 ? .buy
            : usual - share >= Self.edge && median < 0 ? .sell : .unclear
        let returns = chosen.map { sectorForward($0, sector) * 100 }.sorted()
        return SectorOutlook(
            code: history.sectorCodes[sector], lean: lean, beat: beat, cases: chosen.count,
            usualPct: usual * 100, medianReturnPct: returns[returns.count / 2],
            lowReturnPct: returns[returns.count / 10], highReturnPct: returns[returns.count * 9 / 10])
    }

    /// Nil when there is not enough history.
    func report() -> OutlookReport? {
        guard let now = conditions.lastIndex(where: { $0 != nil }), let today = conditions[now] else { return nil }
        let (chosen, candidates) = similar(to: now)
        guard chosen.count >= 10 else { return nil }

        // Replay: make the same call every December since 1975 and see what happened next.
        var buys = TrackRecord()
        var sells = TrackRecord()
        var years: [Int] = []
        for i in history.months.indices where history.months[i] % 100 == 12 && history.months[i] >= 197512 {
            guard i + Self.horizon < history.months.count, conditions[i] != nil else { continue }
            let past = similar(to: i)
            guard past.chosen.count >= 10 else { continue }
            years.append(history.months[i] / 100)
            for sector in history.sectorCodes.indices {
                let call = outlook(sector: sector, chosen: past.chosen, candidates: past.candidates)
                let beatMarket = sectorForward(i, sector) > marketForward(i)
                switch call.lean {
                case .buy:
                    buys.total += 1
                    buys.right += beatMarket ? 1 : 0
                    buys.usualSum += call.usualPct / 100
                case .sell:
                    sells.total += 1
                    sells.right += beatMarket ? 0 : 1
                    sells.usualSum += 1 - call.usualPct / 100
                case .unclear:
                    break
                }
            }
        }

        let sectors = history.sectorCodes.indices
            .map { outlook(sector: $0, chosen: chosen, candidates: candidates) }
            .sorted { ($0.lean.rawValue, -$0.beat) < ($1.lean.rawValue, -$1.beat) }

        return OutlookReport(
            asOfMonth: history.months[now], marketYearPct: today[0] * 100, swingPct: today[1] * 100,
            ratePct: today[2] * 100, rateChangePoints: today[3] * 100, inflationPct: today[4] * 100,
            oilChangePct: today[5] * 100, similarMonths: chosen.map { history.months[$0] }, sectors: sectors,
            buyRecord: buys, sellRecord: sells,
            firstTestYear: years.first ?? 0, lastTestYear: years.last ?? 0,
            model: SectorModel.run(history: history, conditions: conditions),
            local: history.local, missing: history.missing)
    }

    @concurrent
    static func load() async throws -> OutlookReport {
        try report(for: try await SectorDataLoader.load())
    }

    static func report(for history: MarketHistory) throws -> OutlookReport {
        guard let report = AnalogEngine(history: history).report() else {
            throw SectorDataError.tooShort
        }
        return report
    }
}
