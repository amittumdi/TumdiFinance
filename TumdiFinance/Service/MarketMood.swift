import Foundation

/// A gauge of how people or big investors feel, and what the market did after similar readings.
nonisolated struct MoodReading: Identifiable, Codable, Sendable {
    enum Zone: String, Codable, Sendable {
        case low = "Very low", normal = "Normal", high = "Very high"
    }
    var id: String { title }
    let title: String
    let meaning: String
    /// Share of past readings at or below today's, in percent.
    let percentile: Double
    let zone: Zone
    let afterPct: Double
    let afterUpPct: Double
    let months: Int
    let years: Int
    let usualPct: Double
    let usualUpPct: Double
}

nonisolated struct MoodGauge: Sendable {
    let title: String
    let meaning: String
    /// Values keyed yyyymm.
    let series: [Int: Double]
    /// Months it takes until a reading is published.
    let delay: Int
}

nonisolated enum MarketMood {
    static let horizon = 12

    static func read(_ gauge: MoodGauge, history: MarketHistory) -> MoodReading? {
        func value(_ month: Int) -> Double? {
            for back in 0...3 {
                if let found = gauge.series[AnalogEngine.shift(month, by: -back)] { return found }
            }
            return nil
        }
        func zone(_ share: Double) -> MoodReading.Zone {
            share <= 0.2 ? .low : share >= 0.8 ? .high : .normal
        }

        // Each past month is judged only against the readings known by then.
        var seen: [Double] = []
        var cases: [(zone: MoodReading.Zone, result: Double, year: Int)] = []
        for (i, month) in history.months.enumerated() {
            guard let reading = value(AnalogEngine.shift(month, by: -gauge.delay)) else { continue }
            seen.append(reading)
            guard month >= 197500, i + horizon < history.months.count, seen.count >= 60 else { continue }
            let share = Double(seen.filter { $0 <= reading }.count) / Double(seen.count)
            let result = history.marketReturns[(i + 1)...(i + horizon)].reduce(1) { $0 * (1 + $1) } - 1
            cases.append((zone(share), result, month / 100))
        }

        guard let latest = gauge.series.keys.max(), let now = gauge.series[latest], seen.count >= 60 else { return nil }
        let share = Double(seen.filter { $0 <= now }.count) / Double(seen.count)
        let same = cases.filter { $0.zone == zone(share) }
        guard !same.isEmpty, !cases.isEmpty else { return nil }

        func average(_ items: [(zone: MoodReading.Zone, result: Double, year: Int)]) -> (Double, Double) {
            (items.reduce(0) { $0 + $1.result } / Double(items.count) * 100,
             Double(items.filter { $0.result > 0 }.count) / Double(items.count) * 100)
        }
        let after = average(same), usual = average(cases)
        return MoodReading(
            title: gauge.title, meaning: gauge.meaning, percentile: share * 100, zone: zone(share),
            afterPct: after.0, afterUpPct: after.1, months: same.count, years: Set(same.map { $0.year }).count,
            usualPct: usual.0, usualUpPct: usual.1)
    }

    /// Daily values averaged by month.
    static func monthlyAverage(_ csv: String) -> [Int: Double] {
        var totals: [Int: (sum: Double, count: Int)] = [:]
        for line in csv.split(whereSeparator: \.isNewline).dropFirst() {
            let parts = line.split(separator: ",")
            guard parts.count == 2, let value = Double(parts[1]) else { continue }
            let date = parts[0].split(separator: "-")
            if date.count == 3, let year = Int(date[0]), let month = Int(date[1]) {
                let old = totals[year * 100 + month] ?? (0, 0)
                totals[year * 100 + month] = (old.sum + value, old.count + 1)
            }
        }
        return totals.mapValues { $0.sum / Double($0.count) }
    }

    /// The excess bond premium file has the columns date, gz_spread, ebp, est_prob.
    static func bondPremium(_ csv: String) -> [Int: Double] {
        var values: [Int: Double] = [:]
        for line in csv.split(whereSeparator: \.isNewline).dropFirst() {
            let parts = line.split(separator: ",", omittingEmptySubsequences: false)
            guard parts.count >= 3, let value = Double(parts[2]) else { continue }
            let date = parts[0].split(separator: "-")
            if date.count == 3, let year = Int(date[0]), let month = Int(date[1]) {
                values[year * 100 + month] = value
            }
        }
        return values
    }

    /// How widely the region's own market has swung over the past year.
    static func swings(_ history: MarketHistory) -> [Int: Double] {
        var values: [Int: Double] = [:]
        for i in history.months.indices where i >= 11 {
            let year = history.marketReturns[(i - 11)...i]
            let mean = year.reduce(0, +) / 12
            values[history.months[i]] = sqrt(year.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / 11)
        }
        return values
    }

    /// The region's own gauges, plus the VIX, which is watched everywhere. Missing ones are left out.
    @concurrent
    static func load(history: MarketHistory, region: OutlookRegion) async -> [MoodReading] {
        func text(_ address: String, _ name: String) async -> String {
            guard let data = try? await SectorDataLoader.file(address, name: name) else { return "" }
            return SectorDataLoader.text(data)
        }
        var news: [[Int: Double]] = []
        for series in region.newsSeries {
            news.append(SectorDataLoader.parseFred(await text(SectorDataLoader.fred + series, "news-\(series).csv")))
        }
        var uncertainty = RegionData.averageLevels(news)
        // A series that stopped long ago says nothing about today.
        if let newest = uncertainty.keys.max(), let latest = history.months.last,
           newest < AnalogEngine.shift(latest, by: -18) {
            uncertainty = [:]
        }
        let fear = monthlyAverage(await text(SectorDataLoader.fred + "VIXCLS", "vix.csv"))

        var gauges: [MoodGauge] = []
        if region == .usa {
            let households = SectorDataLoader.parseFred(await text(SectorDataLoader.fred + "UMCSENT", "mood.csv"))
            let premium = bondPremium(await text(
                "https://www.federalreserve.gov/econres/notes/feds-notes/ebp_csv.csv", "ebp.csv"))
            gauges = [
                MoodGauge(title: "Public mood", meaning: "How hopeful US households feel (University of Michigan).",
                          series: households, delay: 1),
                MoodGauge(title: "Big investors’ caution", meaning: "Extra return bond investors demand for risk (Federal Reserve).",
                          series: premium, delay: 1)
            ]
        }
        let papers = region == .eastAsia ? "Chinese and Korean newspapers" : "\(region.rawValue) newspapers"
        gauges.append(MoodGauge(title: "News uncertainty",
                                meaning: "How much \(region == .usa ? "US newspapers" : papers) write about policy uncertainty.",
                                series: uncertainty, delay: 1))
        if region != .usa {
            gauges.append(MoodGauge(title: "Market swings", meaning: "How widely this market moved over the past year.",
                                    series: swings(history), delay: 0))
        }
        gauges.append(MoodGauge(title: "Option market fear", meaning: "The US VIX, watched around the world.",
                                series: fear, delay: 0))
        return gauges.compactMap { read($0, history: history) }
    }
}
