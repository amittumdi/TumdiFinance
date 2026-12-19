import Foundation
import Combine

struct IndexCatalogItem: Identifiable, Hashable {
    var id: String { symbol }
    let symbol: String
    let name: String
    let region: String
}

struct WorldIndexSnapshot: Identifiable, Codable {
    let id: UUID
    let symbol: String
    let name: String
    let region: String
    var currentPrice: Double
    var high52W: Double?
    var low52W: Double?
    var ytdReturnPct: Double?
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
        high52W: Double? = nil,
        low52W: Double? = nil,
        ytdReturnPct: Double? = nil,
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
        self.high52W = high52W
        self.low52W = low52W
        self.ytdReturnPct = ytdReturnPct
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
    static let maxSelectedIndices = 10

    static let availableCatalog: [IndexCatalogItem] = [
        IndexCatalogItem(symbol: "^GSPC", name: "S&P 500", region: "USA"),
        IndexCatalogItem(symbol: "^NDX", name: "Nasdaq 100", region: "USA"),
        IndexCatalogItem(symbol: "^DJI", name: "Dow Jones Industrial", region: "USA"),
        IndexCatalogItem(symbol: "^RUT", name: "Russell 2000", region: "USA"),
        IndexCatalogItem(symbol: "^NSEI", name: "NIFTY 50", region: "India"),
        IndexCatalogItem(symbol: "^BSESN", name: "BSE Sensex 30", region: "India"),
        IndexCatalogItem(symbol: "URTH", name: "MSCI World", region: "Global"),
        IndexCatalogItem(symbol: "ACWI", name: "MSCI All Country World", region: "Global"),
        IndexCatalogItem(symbol: "EEM", name: "MSCI Emerging Markets", region: "Emerging"),
        IndexCatalogItem(symbol: "^GDAXI", name: "DAX 40", region: "Germany"),
        IndexCatalogItem(symbol: "^MDAXI", name: "MDAX", region: "Germany"),
        IndexCatalogItem(symbol: "^STOXX50E", name: "EURO STOXX 50", region: "Europe"),
        IndexCatalogItem(symbol: "^FTSE", name: "FTSE 100", region: "UK"),
        IndexCatalogItem(symbol: "^FCHI", name: "CAC 40", region: "France"),
        IndexCatalogItem(symbol: "^SSMI", name: "SMI Zurich", region: "Switzerland"),
        IndexCatalogItem(symbol: "^N225", name: "Nikkei 225", region: "Japan"),
        IndexCatalogItem(symbol: "^HSI", name: "Hang Seng", region: "Hong Kong"),
        IndexCatalogItem(symbol: "^KS11", name: "KOSPI", region: "South Korea"),
        IndexCatalogItem(symbol: "^AXJO", name: "ASX 200", region: "Australia"),
        IndexCatalogItem(symbol: "GC=F", name: "Gold Futures", region: "Commodity")
    ]

    static let defaultSelectedSymbols: [String] = [
        "^GSPC", "^NDX", "^NSEI", "^BSESN", "URTH", "EEM", "^GDAXI"
    ]

    @Published var selectedSymbols: [String] = MarketDataService.defaultSelectedSymbols
    @Published var indices: [WorldIndexSnapshot] = []
    @Published var eurInrRate: Double = 98.50
    @Published var isLoading = false
    @Published var lastUpdated: Date?

    private let cacheKeyIndices = "TumdiFinance_CachedIndices_v11"
    private let cacheKeySelected = "TumdiFinance_SelectedSymbols_v11"
    private let cacheKeyFX = "TumdiFinance_CachedFX_v11"
    private let cacheKeyUpdated = "TumdiFinance_CachedUpdated_v11"

    init() {
        loadCache()
        syncIndicesWithSelection()
    }

    private func loadCache() {
        let defaults = UserDefaults.standard
        if let savedSyms = defaults.stringArray(forKey: cacheKeySelected), !savedSyms.isEmpty {
            self.selectedSymbols = Array(savedSyms.prefix(Self.maxSelectedIndices))
        }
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
        defaults.set(selectedSymbols, forKey: cacheKeySelected)
        if let encoded = try? JSONEncoder().encode(indices) {
            defaults.set(encoded, forKey: cacheKeyIndices)
        }
        defaults.set(eurInrRate, forKey: cacheKeyFX)
        if let updated = lastUpdated {
            defaults.set(updated, forKey: cacheKeyUpdated)
        }
    }

    func updateSelectedSymbols(_ newSymbols: [String]) {
        selectedSymbols = Array(newSymbols.prefix(Self.maxSelectedIndices))
        syncIndicesWithSelection()
        saveCache()
        Task {
            await refreshLiveQuotes()
        }
    }

    private func syncIndicesWithSelection() {
        var existingBySym: [String: WorldIndexSnapshot] = [:]
        for item in indices { existingBySym[item.symbol] = item }
        indices = selectedSymbols.compactMap { sym in
            if let existing = existingBySym[sym] { return existing }
            guard let cat = Self.availableCatalog.first(where: { $0.symbol == sym }) else { return nil }
            return WorldIndexSnapshot(symbol: cat.symbol, name: cat.name, region: cat.region)
        }
    }

    func refreshLiveQuotes() async {
        isLoading = true
        defer { isLoading = false }

        if let fxSeries = await fetchDailyHistory(symbol: "EURINR=X", range: "5d"),
           let latestFX = fxSeries.regularMarketPrice ?? fxSeries.points.last?.close {
            self.eurInrRate = latestFX
        }

        syncIndicesWithSelection()
        for idx in indices.indices {
            let sym = indices[idx].symbol
            if let history = await fetchDailyHistory(symbol: sym, range: "max"), !history.points.isEmpty {
                let latestPrice = history.regularMarketPrice ?? history.points.last!.close
                let range52 = compute52WRange(points: history.points, endPrice: latestPrice)

                indices[idx].currentPrice = latestPrice
                indices[idx].high52W = range52.high
                indices[idx].low52W = range52.low
                indices[idx].ytdReturnPct = computeYTD(points: history.points, endPrice: latestPrice)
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
        let points: [PricePoint]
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
            return HistorySeries(regularMarketPrice: latestPrice, points: points)
        } catch {
            return nil
        }
    }

    private func compute52WRange(points: [PricePoint], endPrice: Double) -> (high: Double?, low: Double?) {
        guard !points.isEmpty else { return (nil, nil) }
        let oneYearAgoTs = Date().timeIntervalSince1970 - (365.25 * 86400.0)
        let recent = points.filter { $0.timestamp >= oneYearAgoTs }.map { $0.close }
        guard !recent.isEmpty else { return (nil, nil) }
        let high = max(recent.max() ?? endPrice, endPrice)
        let low = min(recent.min() ?? endPrice, endPrice)
        return (high, low)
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
