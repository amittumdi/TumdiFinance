import Foundation

nonisolated struct PriceBar: Codable, Sendable {
    let date: Date
    let close: Double
}

nonisolated struct PriceHistory: Codable, Sendable {
    let symbol: String
    let name: String
    let currency: String
    let isDaily: Bool
    let bars: [PriceBar]
}

nonisolated struct SymbolMatch: Identifiable, Sendable {
    var id: String { symbol }
    let symbol: String
    let name: String
    let exchange: String
}

nonisolated enum HistoryError: LocalizedError {
    case notFound(String)
    case unavailable

    var errorDescription: String? {
        switch self {
        case .notFound(let symbol): return "Yahoo Finance has no price history for \(symbol)."
        case .unavailable: return "Price history could not be loaded. Check your connection and try again."
        }
    }
}

// MARK: - Loading

nonisolated enum HistoryService {
    private nonisolated struct Response: Decodable {
        nonisolated struct Chart: Decodable { let result: [Result]? }
        nonisolated struct Result: Decodable {
            let meta: Meta
            let timestamp: [Double]?
            let indicators: Indicators
        }
        nonisolated struct Meta: Decodable {
            let currency: String?
            let longName: String?
            let shortName: String?
            let dataGranularity: String?
        }
        nonisolated struct Indicators: Decodable {
            nonisolated struct Quote: Decodable { let close: [Double?]? }
            nonisolated struct Adjusted: Decodable { let adjclose: [Double?]? }
            let quote: [Quote]?
            let adjclose: [Adjusted]?
        }
        let chart: Chart
    }

    private nonisolated struct Found: Decodable {
        nonisolated struct Quote: Decodable {
            let symbol: String?
            let shortname: String?
            let longname: String?
            let exchDisp: String?
        }
        let quotes: [Quote]
    }

    fileprivate static func data(path: String, query: [URLQueryItem]) async throws -> Data {
        for host in ["query1.finance.yahoo.com", "query2.finance.yahoo.com"] {
            var parts = URLComponents()
            parts.scheme = "https"
            parts.host = host
            parts.path = path
            parts.queryItems = query
            guard let url = parts.url else { continue }
            var request = URLRequest(url: url, timeoutInterval: 12)
            request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200 {
                return data
            }
        }
        try Task.checkCancellation()
        throw HistoryError.unavailable
    }

    /// Every daily close since 1970 (or listing), adjusted for dividends and splits where Yahoo provides it.
    @concurrent
    static func history(symbol: String) async throws -> PriceHistory {
        let key = "prices-\(symbol)"
        if let stored = DataCache.read(PriceHistory.self, key: key, maxAge: DataCache.priceAge) {
            return stored.value
        }
        do {
            let fresh = try await download(symbol: symbol)
            DataCache.write(fresh, key: key)
            return fresh
        } catch {
            // Without a connection, older prices are better than none.
            if !Task.isCancelled,
               let old = DataCache.read(PriceHistory.self, key: key, maxAge: 7 * 86_400) {
                return old.value
            }
            throw error
        }
    }

    private static func download(symbol: String) async throws -> PriceHistory {
        let now = Int(Date().timeIntervalSince1970)
        let raw = try await data(path: "/v8/finance/chart/\(symbol)", query: [
            URLQueryItem(name: "period1", value: "0"),
            URLQueryItem(name: "period2", value: String(now)),
            URLQueryItem(name: "interval", value: "1d"),
            URLQueryItem(name: "events", value: "div,splits")
        ])
        guard let result = (try? JSONDecoder().decode(Response.self, from: raw))?.chart.result?.first,
              let stamps = result.timestamp else { throw HistoryError.notFound(symbol) }
        let closes = result.indicators.adjclose?.first?.adjclose ?? result.indicators.quote?.first?.close ?? []
        var bars: [PriceBar] = []
        for (stamp, close) in zip(stamps, closes) {
            if let close, close > 0 {
                bars.append(PriceBar(date: Date(timeIntervalSince1970: stamp), close: close))
            }
        }
        guard bars.count > 1 else { throw HistoryError.notFound(symbol) }
        return PriceHistory(
            symbol: symbol,
            name: result.meta.longName ?? result.meta.shortName ?? symbol,
            currency: result.meta.currency ?? "",
            isDaily: (result.meta.dataGranularity ?? "1d") == "1d",
            bars: bars)
    }

    @concurrent
    static func search(_ text: String) async throws -> [SymbolMatch] {
        let raw = try await data(path: "/v1/finance/search", query: [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "quotesCount", value: "8"),
            URLQueryItem(name: "newsCount", value: "0")
        ])
        return try JSONDecoder().decode(Found.self, from: raw).quotes.compactMap { quote in
            guard let symbol = quote.symbol else { return nil }
            return SymbolMatch(symbol: symbol, name: quote.longname ?? quote.shortname ?? symbol,
                               exchange: quote.exchDisp ?? "")
        }
    }
}

// MARK: - Statistics

nonisolated struct Drawdown: Sendable {
    let pct: Double
    let peak: Date
    let trough: Date
    let recovered: Date?
}

nonisolated struct YearReturn: Identifiable, Sendable {
    var id: Int { year }
    let year: Int
    let pct: Double
}

nonisolated struct HoldingResult: Identifiable, Sendable {
    var id: Int { years }
    let years: Int
    let positivePct: Double
    let worstPerYearPct: Double
    let medianPerYearPct: Double
    let bestPerYearPct: Double
}

nonisolated struct HistoryStats: Sendable {
    let bars: [PriceBar]
    let spanYears: Double
    let totalReturnPct: Double
    /// Only for periods of at least one year.
    let perYearPct: Double?
    let volatilityPct: Double
    let worstFall: Drawdown
    let belowPeakPct: Double
    let vsAverage200Pct: Double?
    let calendarYears: [YearReturn]
    let holdings: [HoldingResult]

    private static let yearSeconds = 365.25 * 86_400

    /// `years` nil means the whole history.
    static func make(bars all: [PriceBar], years: Int?, now: Date = Date()) -> HistoryStats? {
        var bars = all
        if let years {
            let cutoff = now.addingTimeInterval(-Double(years) * yearSeconds)
            // Start from the last close on or before the cutoff.
            let start = all.lastIndex { $0.date <= cutoff } ?? 0
            bars = Array(all[start...])
        }
        guard bars.count > 1, let first = bars.first, let last = bars.last, first.close > 0 else { return nil }

        let span = last.date.timeIntervalSince(first.date) / yearSeconds
        let total = (last.close / first.close - 1) * 100
        // A few days short of a full year still counts as one.
        let perYear = span >= 0.98 ? (pow(last.close / first.close, 1 / span) - 1) * 100 : nil

        var logs: [Double] = []
        for i in 1..<bars.count { logs.append(log(bars[i].close / bars[i - 1].close)) }
        let mean = logs.reduce(0, +) / Double(logs.count)
        let variance = logs.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(max(logs.count - 1, 1))
        let perYearBars = span > 0 ? Double(logs.count) / span : 252
        let volatility = sqrt(variance * perYearBars) * 100

        var peak = first
        var worstPct = 0.0
        var worstPeak = first
        var worstTrough = first
        var recovered: Date?
        for bar in bars {
            if bar.close >= peak.close {
                if recovered == nil && worstPct < 0 && peak.date == worstPeak.date { recovered = bar.date }
                peak = bar
            }
            let fall = (bar.close / peak.close - 1) * 100
            if fall < worstPct {
                worstPct = fall
                worstPeak = peak
                worstTrough = bar
                recovered = nil
            }
        }
        let belowPeak = (last.close / peak.close - 1) * 100

        var average: Double?
        if all.count >= 200 {
            let mean200 = all.suffix(200).reduce(0) { $0 + $1.close } / 200
            average = (last.close / mean200 - 1) * 100
        }

        // Calendar years need the previous year's last close, so the first year is left out.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        var yearEnds: [(year: Int, close: Double)] = []
        for bar in bars {
            let year = calendar.component(.year, from: bar.date)
            if yearEnds.last?.year == year {
                yearEnds[yearEnds.count - 1].close = bar.close
            } else {
                yearEnds.append((year, bar.close))
            }
        }
        var calendarYears: [YearReturn] = []
        for i in 1..<max(yearEnds.count, 1) {
            calendarYears.append(YearReturn(year: yearEnds[i].year,
                                            pct: (yearEnds[i].close / yearEnds[i - 1].close - 1) * 100))
        }

        var holdings: [HoldingResult] = []
        for hold in [1, 3, 5, 10] {
            var results: [Double] = []
            var end = 0
            // A new holding period starts about every month (21 trading days).
            for start in stride(from: 0, to: bars.count, by: 21) {
                let target = bars[start].date.addingTimeInterval(Double(hold) * yearSeconds)
                while end < bars.count && bars[end].date < target { end += 1 }
                if end >= bars.count { break }
                results.append((pow(bars[end].close / bars[start].close, 1 / Double(hold)) - 1) * 100)
            }
            guard results.count >= 12 else { continue }
            let sorted = results.sorted()
            holdings.append(HoldingResult(
                years: hold,
                positivePct: Double(results.filter { $0 > 0 }.count) / Double(results.count) * 100,
                worstPerYearPct: sorted[0],
                medianPerYearPct: sorted[sorted.count / 2],
                bestPerYearPct: sorted[sorted.count - 1]))
        }

        return HistoryStats(
            bars: bars, spanYears: span, totalReturnPct: total, perYearPct: perYear,
            volatilityPct: volatility,
            worstFall: Drawdown(pct: worstPct, peak: worstPeak.date, trough: worstTrough.date, recovered: recovered),
            belowPeakPct: belowPeak, vsAverage200Pct: average,
            calendarYears: Array(calendarYears.reversed()), holdings: holdings)
    }
}

// MARK: - Company details

private nonisolated struct ProfileSearch: Decodable {
    nonisolated struct Quote: Decodable {
        let symbol: String?
        let shortname: String?
        let longname: String?
        let quoteType: String?
        let exchange: String?
        let sector: String?
        let sectorDisp: String?
        let industry: String?
        let industryDisp: String?
    }
    let quotes: [Quote]
}

private nonisolated struct RelatedSymbols: Decodable {
    nonisolated struct Finance: Decodable { let result: [Entry]? }
    nonisolated struct Entry: Decodable { let recommendedSymbols: [Item]? }
    nonisolated struct Item: Decodable { let symbol: String }
    let finance: Finance
}

extension HistoryService {
    /// Sector, industry and exchange of one symbol; nil if Yahoo does not answer.
    @concurrent
    static func profile(symbol: String) async -> CompanyProfile? {
        guard let raw = try? await data(path: "/v1/finance/search", query: [
                  URLQueryItem(name: "q", value: symbol),
                  URLQueryItem(name: "quotesCount", value: "8"),
                  URLQueryItem(name: "newsCount", value: "0")
              ]),
              let quote = (try? JSONDecoder().decode(ProfileSearch.self, from: raw))?.quotes.first(where: { $0.symbol == symbol })
        else { return nil }
        return CompanyProfile(
            symbol: symbol, name: quote.longname ?? quote.shortname ?? symbol,
            type: quote.quoteType ?? "", exchange: quote.exchange ?? "",
            sector: quote.sector ?? quote.sectorDisp ?? "",
            industry: quote.industry ?? quote.industryDisp ?? "")
    }

    /// Symbols Yahoo shows as related. A fallback when the industry is not known to the app.
    @concurrent
    static func related(symbol: String) async -> [String] {
        guard let raw = try? await data(path: "/v6/finance/recommendationsbysymbol/\(symbol)", query: []),
              let found = try? JSONDecoder().decode(RelatedSymbols.self, from: raw)
        else { return [] }
        return found.finance.result?.first?.recommendedSymbols?.map { $0.symbol } ?? []
    }
}

// MARK: - Report

nonisolated struct ComparedSeries: Identifiable, Sendable {
    var id: String { symbol }
    let symbol: String
    let stats: HistoryStats
    /// Thinned out for drawing.
    let points: [PriceBar]
}

/// Everything the screen shows, calculated once and away from the main thread.
nonisolated struct HistoryReport: Sendable {
    let symbol: String
    let years: Int?
    let stats: HistoryStats?
    let points: [PriceBar]
    /// The selected instrument first, then its peers, all over the same dates.
    let compared: [ComparedSeries]

    private static func thinned(_ bars: [PriceBar], to count: Int) -> [PriceBar] {
        let step = max(1, bars.count / count)
        var points = stride(from: 0, to: bars.count, by: step).map { bars[$0] }
        if let last = bars.last, points.last?.date != last.date { points.append(last) }
        return points
    }

    @concurrent
    static func build(selected: PriceHistory, peers: [PriceHistory], years: Int?) async -> HistoryReport {
        let stats = HistoryStats.make(bars: selected.bars, years: years)
        var compared: [ComparedSeries] = []
        if let stats, !peers.isEmpty {
            let everyone = [selected] + peers
            let latestStart = everyone.compactMap { $0.bars.first?.date }.max() ?? stats.bars[0].date
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
            let start = calendar.startOfDay(for: max(stats.bars[0].date, latestStart))
            for history in everyone {
                if let own = HistoryStats.make(bars: history.bars.filter { $0.date >= start }, years: nil) {
                    compared.append(ComparedSeries(symbol: history.symbol, stats: own, points: thinned(own.bars, to: 200)))
                }
            }
        }
        return HistoryReport(symbol: selected.symbol, years: years, stats: stats,
                             points: thinned(stats?.bars ?? [], to: 300), compared: compared)
    }
}

// MARK: - Prices and splits

extension HistoryService {
    /// Closes adjusted for splits but not dividends, which is what earnings per share compare with.
    @concurrent
    static func pricesAndSplits(symbol: String) async -> (closes: [(date: String, close: Double)], splits: [StockSplit]) {
        let now = Int(Date().timeIntervalSince1970)
        guard let raw = try? await data(path: "/v8/finance/chart/\(symbol)", query: [
                  URLQueryItem(name: "period1", value: String(now - 20 * 31_557_600)),
                  URLQueryItem(name: "period2", value: String(now)),
                  URLQueryItem(name: "interval", value: "1d"),
                  URLQueryItem(name: "events", value: "splits")
              ]),
              let result = (try? JSONDecoder().decode(SplitResponse.self, from: raw))?.chart.result?.first,
              let stamps = result.timestamp else { return ([], []) }

        let format = Date.ISO8601FormatStyle().year().month().day()
        var closes: [(date: String, close: Double)] = []
        for (stamp, close) in zip(stamps, result.indicators.quote.first?.close ?? []) {
            if let close, close > 0 {
                closes.append((Date(timeIntervalSince1970: stamp).formatted(format), close))
            }
        }
        let splits = (result.events?.splits ?? [:]).values.compactMap { split -> StockSplit? in
            guard split.numerator > 0, split.denominator > 0 else { return nil }
            return StockSplit(date: Date(timeIntervalSince1970: split.date).formatted(format),
                              ratio: split.numerator / split.denominator)
        }
        return (closes, splits)
    }
}

private nonisolated struct SplitResponse: Decodable {
    nonisolated struct Chart: Decodable { let result: [Entry]? }
    nonisolated struct Entry: Decodable {
        let timestamp: [Double]?
        let indicators: Indicators
        let events: Events?
    }
    nonisolated struct Indicators: Decodable { let quote: [Quote] }
    nonisolated struct Quote: Decodable { let close: [Double?]? }
    nonisolated struct Events: Decodable { let splits: [String: Split]? }
    nonisolated struct Split: Decodable {
        let date: Double
        let numerator: Double
        let denominator: Double
    }
    let chart: Chart
}

// MARK: - Month-end prices

private nonisolated struct MonthlyResponse: Decodable {
    nonisolated struct Chart: Decodable { let result: [Entry]? }
    nonisolated struct Entry: Decodable {
        let meta: Meta
        let timestamp: [Double]?
        let indicators: Indicators
    }
    nonisolated struct Meta: Decodable { let gmtoffset: Double? }
    nonisolated struct Indicators: Decodable {
        let quote: [Quote]?
        let adjclose: [Adjusted]?
    }
    nonisolated struct Quote: Decodable { let close: [Double?]? }
    nonisolated struct Adjusted: Decodable { let adjclose: [Double?]? }
    let chart: Chart
}

extension HistoryService {
    /// Month-end closes keyed yyyymm. About twenty times smaller than the daily history.
    @concurrent
    static func monthly(symbol: String) async -> [Int: Double] {
        let key = "monthly-\(symbol)"
        if let stored = DataCache.read([Int: Double].self, key: key, maxAge: DataCache.priceAge) {
            return stored.value
        }
        let now = Int(Date().timeIntervalSince1970)
        guard let raw = try? await data(path: "/v8/finance/chart/\(symbol)", query: [
                  URLQueryItem(name: "period1", value: String(now - 40 * 31_557_600)),
                  URLQueryItem(name: "period2", value: String(now)),
                  URLQueryItem(name: "interval", value: "1mo"),
                  URLQueryItem(name: "events", value: "div,splits")
              ]),
              let result = (try? JSONDecoder().decode(MonthlyResponse.self, from: raw))?.chart.result?.first,
              let stamps = result.timestamp,
              let closes = result.indicators.adjclose?.first?.adjclose ?? result.indicators.quote?.first?.close
        else {
            return DataCache.read([Int: Double].self, key: key, maxAge: 7 * 86_400)?.value ?? [:]
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        var months: [Int: Double] = [:]
        for (stamp, close) in zip(stamps, closes) {
            guard let close, close > 0 else { continue }
            // A bar starts at local midnight on the 1st. Half a day of slack covers summer time.
            let local = Date(timeIntervalSince1970: stamp + (result.meta.gmtoffset ?? 0) + 43_200)
            let parts = calendar.dateComponents([.year, .month], from: local)
            months[(parts.year ?? 0) * 100 + (parts.month ?? 0)] = close
        }
        if !months.isEmpty { DataCache.write(months, key: key) }
        return months
    }
}
