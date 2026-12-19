import Foundation
import Combine

struct WorldIndexSnapshot: Identifiable, Codable {
    let id: UUID
    let symbol: String
    let name: String
    let region: String
    var currentPrice: Double
    var dailyChangePct: Double
    var ytdReturnPct: Double?
    var sma200: Double?
    var distanceFrom52WHighPct: Double?
    var oneYearReturnPct: Double
    var cagr5Y: Double?
    var cagr10Y: Double?
    var cagr15Y: Double?
    var cagr20Y: Double?
    var cagr30Y: Double?

    init(
        id: UUID = UUID(),
        symbol: String,
        name: String,
        region: String,
        currentPrice: Double = 0,
        dailyChangePct: Double = 0,
        ytdReturnPct: Double? = nil,
        sma200: Double? = nil,
        distanceFrom52WHighPct: Double? = nil,
        oneYearReturnPct: Double = 0,
        cagr5Y: Double? = nil,
        cagr10Y: Double? = nil,
        cagr15Y: Double? = nil,
        cagr20Y: Double? = nil,
        cagr30Y: Double? = nil
    ) {
        self.id = id
        self.symbol = symbol
        self.name = name
        self.region = region
        self.currentPrice = currentPrice
        self.dailyChangePct = dailyChangePct
        self.ytdReturnPct = ytdReturnPct
        self.sma200 = sma200
        self.distanceFrom52WHighPct = distanceFrom52WHighPct
        self.oneYearReturnPct = oneYearReturnPct
        self.cagr5Y = cagr5Y
        self.cagr10Y = cagr10Y
        self.cagr15Y = cagr15Y
        self.cagr20Y = cagr20Y
        self.cagr30Y = cagr30Y
    }
}

@MainActor
final class MarketDataService: ObservableObject {
    @Published var indices: [WorldIndexSnapshot] = MarketDataService.initialIndexDefinitions
    @Published var eurInrRate: Double = 98.50
    @Published var isLoading = false
    @Published var lastUpdated: Date?

    private let cacheKeyIndices = "TumdiFinance_CachedIndices_v10"
    private let cacheKeyFX = "TumdiFinance_CachedFX_v10"
    private let cacheKeyUpdated = "TumdiFinance_CachedUpdated_v10"

    static let initialIndexDefinitions: [WorldIndexSnapshot] = [
        WorldIndexSnapshot(symbol: "^GSPC", name: "S&P 500", region: "USA"),
        WorldIndexSnapshot(symbol: "^NDX", name: "Nasdaq 100", region: "USA"),
        WorldIndexSnapshot(symbol: "^NSEI", name: "NIFTY 50", region: "India"),
        WorldIndexSnapshot(symbol: "^BSESN", name: "BSE Sensex 30", region: "India"),
        WorldIndexSnapshot(symbol: "URTH", name: "MSCI World", region: "Global"),
        WorldIndexSnapshot(symbol: "EEM", name: "MSCI EM", region: "Emerging"),
        WorldIndexSnapshot(symbol: "^GDAXI", name: "DAX 40", region: "Germany")
    ]

    init() {
        loadCache()
    }

    private func loadCache() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: cacheKeyIndices),
           let decoded = try? JSONDecoder().decode([WorldIndexSnapshot].self, from: data),
           !decoded.isEmpty {
            self.indices = decoded
        }
        let savedFX = defaults.double(forKey: cacheKeyFX)
        if savedFX > 0 { self.eurInrRate = savedFX }
        if let ts = defaults.object(forKey: cacheKeyUpdated) as? Date {
            self.lastUpdated = ts
        }
    }

    private func saveCache() {
        let defaults = UserDefaults.standard
        if let encoded = try? JSONEncoder().encode(indices) {
            defaults.set(encoded, forKey: cacheKeyIndices)
        }
        defaults.set(eurInrRate, forKey: cacheKeyFX)
        if let updated = lastUpdated {
            defaults.set(updated, forKey: cacheKeyUpdated)
        }
    }

    func refreshLiveQuotes() async {
        isLoading = true
        defer { isLoading = false }

        if let fxQuote = await fetchLatestPriceAndDailyChange(symbol: "EURINR=X") {
            self.eurInrRate = fxQuote.price
        }

        for idx in indices.indices {
            let sym = indices[idx].symbol
            if let history = await fetchDailyHistory(symbol: sym, range: "max"), !history.points.isEmpty {
                let latestPrice = history.regularMarketPrice ?? history.points.last!.close
                let dailyPct = history.dailyChangePct

                indices[idx].currentPrice = latestPrice
                indices[idx].dailyChangePct = dailyPct
                indices[idx].ytdReturnPct = computeYTD(points: history.points, endPrice: latestPrice)
                indices[idx].sma200 = computeSMA200(points: history.points)
                indices[idx].distanceFrom52WHighPct = computeDistanceFrom52WHigh(points: history.points, endPrice: latestPrice)
                indices[idx].oneYearReturnPct = computeDynamicCAGR(points: history.points, endPrice: latestPrice, years: 1) ?? 0
                indices[idx].cagr5Y = computeDynamicCAGR(points: history.points, endPrice: latestPrice, years: 5)
                indices[idx].cagr10Y = computeDynamicCAGR(points: history.points, endPrice: latestPrice, years: 10)
                indices[idx].cagr15Y = computeDynamicCAGR(points: history.points, endPrice: latestPrice, years: 15)
                indices[idx].cagr20Y = computeDynamicCAGR(points: history.points, endPrice: latestPrice, years: 20)
                indices[idx].cagr30Y = computeDynamicCAGR(points: history.points, endPrice: latestPrice, years: 30)
            }
        }
        lastUpdated = Date()
        saveCache()
    }

    private struct PricePoint {
        let timestamp: TimeInterval
        let close: Double
    }

    private struct HistorySeries {
        let regularMarketPrice: Double?
        let dailyChangePct: Double
        let points: [PricePoint]
    }

    private func fetchLatestPriceAndDailyChange(symbol: String) async -> (price: Double, dailyPct: Double)? {
        guard let series = await fetchDailyHistory(symbol: symbol, range: "5d"),
              let latest = series.regularMarketPrice ?? series.points.last?.close else {
            return nil
        }
        return (latest, series.dailyChangePct)
    }

    private func fetchDailyHistory(symbol: String, range: String) async -> HistorySeries? {
        let encoded = symbol.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? symbol
        guard let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encoded)?interval=1d&range=\(range)") else {
            return nil
        }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            guard let chart = json?["chart"] as? [String: Any],
                  let results = chart["result"] as? [[String: Any]],
                  let first = results.first,
                  let meta = first["meta"] as? [String: Any],
                  let timestamps = first["timestamp"] as? [TimeInterval],
                  let indicators = first["indicators"] as? [String: Any],
                  let quoteArr = indicators["quote"] as? [[String: Any]],
                  let closes = quoteArr.first?["close"] as? [Double?] else {
                return nil
            }

            var points: [PricePoint] = []
            points.reserveCapacity(min(timestamps.count, closes.count))
            for i in 0..<min(timestamps.count, closes.count) {
                if let c = closes[i], c.isFinite, c > 0 {
                    points.append(PricePoint(timestamp: timestamps[i], close: c))
                }
            }
            guard !points.isEmpty else { return nil }

            let latestPrice = (meta["regularMarketPrice"] as? Double) ?? points.last!.close
            let prevClose = (meta["previousClose"] as? Double) ?? (meta["chartPreviousClose"] as? Double) ?? latestPrice
            let dailyPct = prevClose > 0 ? ((latestPrice - prevClose) / prevClose) * 100.0 : 0

            return HistorySeries(
                regularMarketPrice: latestPrice,
                dailyChangePct: dailyPct,
                points: points
            )
        } catch {
            return nil
        }
    }

    private func computeYTD(points: [PricePoint], endPrice: Double) -> Double? {
        guard endPrice > 0, !points.isEmpty else { return nil }
        let cal = Calendar.current
        let currentYear = cal.component(.year, from: Date())
        guard let startOfYear = cal.date(from: DateComponents(year: currentYear, month: 1, day: 1)) else { return nil }
        let startTs = startOfYear.timeIntervalSince1970
        let anchor = points.last(where: { $0.timestamp < startTs }) ?? points.first(where: { $0.timestamp >= startTs })
        guard let base = anchor?.close, base > 0 else { return nil }
        return ((endPrice - base) / base) * 100.0
    }

    private func computeSMA200(points: [PricePoint]) -> Double? {
        guard points.count >= 200 else { return nil }
        let last200 = points.suffix(200)
        let sum = last200.reduce(0.0) { $0 + $1.close }
        return sum / 200.0
    }

    private func computeDistanceFrom52WHigh(points: [PricePoint], endPrice: Double) -> Double? {
        guard endPrice > 0, !points.isEmpty else { return nil }
        let oneYearAgoTs = Date().timeIntervalSince1970 - (365.25 * 86400.0)
        let recent = points.filter { $0.timestamp >= oneYearAgoTs }
        guard let high52W = recent.map({ $0.close }).max(), high52W > 0 else { return nil }
        return ((endPrice - high52W) / high52W) * 100.0
    }

    private func computeDynamicCAGR(points: [PricePoint], endPrice: Double, years: Int) -> Double? {
        guard years >= 1, endPrice > 0, !points.isEmpty else { return nil }
        let now = Date()
        guard let targetDate = Calendar.current.date(byAdding: .year, value: -years, to: now) else { return nil }
        let targetTs = targetDate.timeIntervalSince1970
        let earliestTs = points.first!.timestamp
        let minRequiredSpanSeconds = Double(years) * 365.25 * 86400.0 * 0.95
        let nowTs = now.timeIntervalSince1970
        guard (nowTs - earliestTs) >= minRequiredSpanSeconds else { return nil }

        let anchorPoint = points.last(where: { $0.timestamp <= targetTs }) ?? points.first!
        let startPrice = anchorPoint.close
        guard startPrice > 0 else { return nil }
        let elapsedSeconds = max(nowTs - anchorPoint.timestamp, 86400.0)
        let elapsedYears = elapsedSeconds / (365.25 * 86400.0)
        guard elapsedYears > 0 else { return nil }

        let cagr = (pow(endPrice / startPrice, 1.0 / elapsedYears) - 1.0) * 100.0
        return cagr.isFinite ? cagr : nil
    }
}
