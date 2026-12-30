import Foundation
import Combine

enum MarketInstrumentKind: String, Codable {
    case index = "Index"
    case etc = "ETC"
}

struct IndexCatalogItem: Identifiable, Hashable {
    var id: String { symbol }
    let symbol: String
    var name: String
    var region: String
    let kind: MarketInstrumentKind
}

struct WorldIndexSnapshot: Identifiable, Codable {
    let id: UUID
    let symbol: String
    var name: String
    var region: String
    var kind: MarketInstrumentKind
    var currentPrice: Double
    var high52W: Double?
    var low52W: Double?
    var ytdReturnPct: Double?
    var oneYearReturnPct: Double?
    var cagr5Y: Double?
    var cagr10Y: Double?
    var cagr15Y: Double?
    var cagr20Y: Double?
    var cagr30Y: Double?
    /// About one year of closes, sampled weekly.
    var spark: [Double]? = nil

    init(
        id: UUID = UUID(),
        symbol: String,
        name: String,
        region: String,
        kind: MarketInstrumentKind = .index,
        currentPrice: Double = 0,
        high52W: Double? = nil,
        low52W: Double? = nil,
        ytdReturnPct: Double? = nil,
        oneYearReturnPct: Double? = nil,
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
        self.kind = kind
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

    enum CodingKeys: String, CodingKey {
        case id, symbol, name, region, kind, currentPrice, high52W, low52W, ytdReturnPct, oneYearReturnPct, cagr5Y, cagr10Y, cagr15Y, cagr20Y, cagr30Y, spark
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        symbol = try container.decode(String.self, forKey: .symbol)
        name = try container.decode(String.self, forKey: .name)
        region = try container.decode(String.self, forKey: .region)
        kind = try container.decodeIfPresent(MarketInstrumentKind.self, forKey: .kind) ?? .index
        currentPrice = try container.decodeIfPresent(Double.self, forKey: .currentPrice) ?? 0
        high52W = try container.decodeIfPresent(Double.self, forKey: .high52W)
        low52W = try container.decodeIfPresent(Double.self, forKey: .low52W)
        ytdReturnPct = try container.decodeIfPresent(Double.self, forKey: .ytdReturnPct)
        oneYearReturnPct = try container.decodeIfPresent(Double.self, forKey: .oneYearReturnPct)
        cagr5Y = try container.decodeIfPresent(Double.self, forKey: .cagr5Y)
        cagr10Y = try container.decodeIfPresent(Double.self, forKey: .cagr10Y)
        cagr15Y = try container.decodeIfPresent(Double.self, forKey: .cagr15Y)
        cagr20Y = try container.decodeIfPresent(Double.self, forKey: .cagr20Y)
        cagr30Y = try container.decodeIfPresent(Double.self, forKey: .cagr30Y)
        spark = try container.decodeIfPresent([Double].self, forKey: .spark)
    }
}

@MainActor
final class MarketDataService: ObservableObject {
    static let maxSelectedIndices = 12

    static let availableCatalog: [IndexCatalogItem] = [
        // Famous World & Regional Indices
        IndexCatalogItem(symbol: "^GSPC", name: "S&P 500", region: "USA", kind: .index),
        IndexCatalogItem(symbol: "^NDX", name: "Nasdaq 100", region: "USA", kind: .index),
        IndexCatalogItem(symbol: "^DJI", name: "Dow Jones Industrial", region: "USA", kind: .index),
        IndexCatalogItem(symbol: "^RUT", name: "Russell 2000", region: "USA", kind: .index),
        IndexCatalogItem(symbol: "^NSEI", name: "NIFTY 50", region: "India", kind: .index),
        IndexCatalogItem(symbol: "^BSESN", name: "BSE Sensex 30", region: "India", kind: .index),
        IndexCatalogItem(symbol: "URTH", name: "MSCI World", region: "Global", kind: .index),
        IndexCatalogItem(symbol: "ACWI", name: "MSCI All Country World", region: "Global", kind: .index),
        IndexCatalogItem(symbol: "EEM", name: "MSCI Emerging Markets", region: "Emerging", kind: .index),
        IndexCatalogItem(symbol: "^GDAXI", name: "DAX 40", region: "Germany", kind: .index),
        IndexCatalogItem(symbol: "^MDAXI", name: "MDAX", region: "Germany", kind: .index),
        IndexCatalogItem(symbol: "^STOXX50E", name: "EURO STOXX 50", region: "Europe", kind: .index),
        IndexCatalogItem(symbol: "^FTSE", name: "FTSE 100", region: "UK", kind: .index),
        IndexCatalogItem(symbol: "^FCHI", name: "CAC 40", region: "France", kind: .index),
        IndexCatalogItem(symbol: "^SSMI", name: "SMI Zurich", region: "Switzerland", kind: .index),
        IndexCatalogItem(symbol: "^N225", name: "Nikkei 225", region: "Japan", kind: .index),
        IndexCatalogItem(symbol: "^HSI", name: "Hang Seng", region: "Hong Kong", kind: .index),
        IndexCatalogItem(symbol: "^KS11", name: "KOSPI", region: "South Korea", kind: .index),
        IndexCatalogItem(symbol: "^AXJO", name: "ASX 200", region: "Australia", kind: .index),
        IndexCatalogItem(symbol: "GC=F", name: "Gold Futures", region: "Commodity", kind: .index),

        // Famous Gold & Commodity ETCs
        IndexCatalogItem(symbol: "4GLD.DE", name: "Xetra-Gold ETC", region: "Xetra • Gold", kind: .etc),
        IndexCatalogItem(symbol: "EWG2.DE", name: "EUWAX Gold II ETC", region: "Xetra • Gold", kind: .etc),
        IndexCatalogItem(symbol: "SGLN.L", name: "iShares Physical Gold ETC", region: "London • Gold", kind: .etc),
        IndexCatalogItem(symbol: "SGLD.L", name: "Invesco Physical Gold ETC", region: "London • Gold", kind: .etc),
        IndexCatalogItem(symbol: "PHAG.L", name: "WisdomTree Physical Silver ETC", region: "London • Silver", kind: .etc),
        IndexCatalogItem(symbol: "PHPT.L", name: "WisdomTree Physical Platinum ETC", region: "London • Platinum", kind: .etc)
    ]

    static let defaultSelectedSymbols: [String] = [
        "^GSPC", "^NDX", "^NSEI", "URTH", "^GDAXI", "4GLD.DE", "EWG2.DE", "SGLN.L"
    ]

    @Published var selectedSymbols: [String] = MarketDataService.defaultSelectedSymbols
    @Published var indices: [WorldIndexSnapshot] = []
    @Published var eurInrRate: Double = 98.50
    @Published var isLoading = false
    @Published private(set) var hasLiveFX = false
    @Published private(set) var fxAsOf: Date?
    @Published private(set) var fxSource = ""
    @Published var lastUpdated: Date?

    private let cacheKeyIndices = "TumdiFinance_CachedIndices_v15"
    private let cacheKeySelected = "TumdiFinance_SelectedSymbols_v14"
    private let cacheKeyFX = "TumdiFinance_CachedFX_v15"
    private let cacheKeyUpdated = "TumdiFinance_CachedUpdated_v14"

    nonisolated static let liveRefreshInterval: TimeInterval = 900

    private nonisolated static let fastSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 18
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.urlCache = nil
        return URLSession(configuration: cfg)
    }()

    private var lastLiveRefreshAt: Date?
    private var longHistoryFetchedAt: [String: Date] = [:]

    init() {
        loadCache()
        syncIndicesWithSelection()
    }

    func refreshIfStale(maxAge: TimeInterval = MarketDataService.liveRefreshInterval) async {
        // Launch and "became active" both call this; one download is enough.
        guard !isLoading else { return }
        // Cached prices from an older version have no chart line yet.
        if lastLiveRefreshAt == nil && indices.contains(where: { $0.spark == nil }) {
            await refreshLiveQuotes(force: true)
            return
        }
        let referenceDate = lastLiveRefreshAt ?? lastUpdated
        if let last = referenceDate, Date().timeIntervalSince(last) < maxAge, !indices.isEmpty {
            return
        }
        await refreshLiveQuotes(force: true)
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
        if savedFX > 0 {
            self.eurInrRate = savedFX
            self.hasLiveFX = true
        }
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
        if hasLiveFX { defaults.set(eurInrRate, forKey: cacheKeyFX) }
        if let updated = lastUpdated {
            defaults.set(updated, forKey: cacheKeyUpdated)
        }
    }

    func updateSelectedSymbols(_ newSymbols: [String]) {
        selectedSymbols = Array(newSymbols.prefix(Self.maxSelectedIndices))
        syncIndicesWithSelection()
        saveCache()
        Task {
            await refreshLiveQuotes(force: true)
        }
    }

    private func syncIndicesWithSelection() {
        var existingBySym: [String: WorldIndexSnapshot] = [:]
        for item in indices { existingBySym[item.symbol] = item }
        indices = selectedSymbols.compactMap { (sym: String) -> WorldIndexSnapshot? in
            guard let cat = Self.availableCatalog.first(where: { $0.symbol == sym }) else { return nil }
            if var existing = existingBySym[sym] {
                existing.kind = cat.kind
                existing.name = cat.name
                existing.region = cat.region
                return existing
            }
            return WorldIndexSnapshot(symbol: cat.symbol, name: cat.name, region: cat.region, kind: cat.kind)
        }
    }

    func refreshLiveQuotes(force: Bool = false) async {
        if !force, let last = lastLiveRefreshAt, Date().timeIntervalSince(last) < Self.liveRefreshInterval, !indices.isEmpty {
            return
        }
        isLoading = true
        defer { isLoading = false }

        await refreshFX()

        syncIndicesWithSelection()
        let symbolsToFetch = indices.map { $0.symbol }
        // Monthly history barely changes, so download it at most once a day per symbol.
        let needsLong = Set(indices.filter { index in
            index.cagr5Y == nil || Date().timeIntervalSince(longHistoryFetchedAt[index.symbol] ?? .distantPast) > 86_400
        }.map { $0.symbol })
        // Daily bars for price, 52-week, YTD and 1Y; monthly bars for the long-horizon CAGRs.
        let fetchedBySymbol = await withTaskGroup(of: (String, HistorySeries?, HistorySeries?).self, returning: [String: (daily: HistorySeries, long: HistorySeries?)].self) { group in
            for sym in symbolsToFetch {
                group.addTask {
                    async let daily = self.fetchDailyHistory(symbol: sym, range: "2y")
                    var long: HistorySeries? = nil
                    if needsLong.contains(sym) {
                        long = await self.fetchDailyHistory(symbol: sym, range: "max", interval: "1mo")
                    }
                    return await (sym, daily, long)
                }
            }
            var map: [String: (daily: HistorySeries, long: HistorySeries?)] = [:]
            for await (sym, daily, long) in group {
                if let daily, !daily.points.isEmpty {
                    map[sym] = (daily, long)
                }
            }
            return map
        }
        for idx in indices.indices {
            let sym = indices[idx].symbol
            guard let fetched = fetchedBySymbol[sym] else { continue }
            let history = fetched.daily
            let latestPrice = history.regularMarketPrice ?? history.points.last!.close
            let range52 = compute52WRange(points: history.points, endPrice: latestPrice)

            indices[idx].currentPrice = latestPrice
            let yearAgo = Date().timeIntervalSince1970 - 365.25 * 86400
            let lastYear = history.points.filter { $0.timestamp >= yearAgo }.map { $0.close }
            indices[idx].spark = stride(from: 0, to: lastYear.count, by: 5).map { lastYear[$0] } + [latestPrice]
            indices[idx].high52W = range52.high
            indices[idx].low52W = range52.low
            indices[idx].ytdReturnPct = computeYTD(points: history.points, endPrice: latestPrice)
            indices[idx].oneYearReturnPct = computeDynamicCAGR(points: history.points, endPrice: latestPrice, years: 1)
            if let long = fetched.long {
                longHistoryFetchedAt[sym] = Date()
                // A monthly bar is stamped at the start of its month but holds the month-end close.
                let points = long.points.map { PricePoint(timestamp: min($0.timestamp + 30 * 86400, Date().timeIntervalSince1970), close: $0.close) }
                indices[idx].cagr5Y = computeDynamicCAGR(points: points, endPrice: latestPrice, years: 5)
                indices[idx].cagr10Y = computeDynamicCAGR(points: points, endPrice: latestPrice, years: 10)
                indices[idx].cagr15Y = computeDynamicCAGR(points: points, endPrice: latestPrice, years: 15)
                indices[idx].cagr20Y = computeDynamicCAGR(points: points, endPrice: latestPrice, years: 20)
                indices[idx].cagr30Y = computeDynamicCAGR(points: points, endPrice: latestPrice, years: 30)
            }
        }
        if !fetchedBySymbol.isEmpty {
            lastUpdated = Date()
            lastLiveRefreshAt = Date()
        }
        saveCache()
    }

    /// Yahoo's live EUR/INR quote; the ECB daily reference rate only if Yahoo fails.
    func refreshFX() async {
        if let quote = await fetchYahooFX() {
            eurInrRate = quote.rate
            fxAsOf = quote.time
            fxSource = "Yahoo Finance"
        } else if let rate = await fetchECBFX() {
            eurInrRate = rate
            fxAsOf = nil
            fxSource = "ECB daily rate"
        } else {
            return
        }
        hasLiveFX = true
        UserDefaults.standard.set(eurInrRate, forKey: cacheKeyFX)
    }

    private func fetchYahooFX() async -> (rate: Double, time: Date?)? {
        struct Response: Decodable {
            struct Chart: Decodable { let result: [Result]? }
            struct Result: Decodable { let meta: Meta }
            struct Meta: Decodable { let regularMarketPrice: Double?; let regularMarketTime: Double? }
            let chart: Chart
        }
        for host in ["query1", "query2"] {
            guard let url = URL(string: "https://\(host).finance.yahoo.com/v8/finance/chart/EURINR=X?interval=1m&range=1d") else { continue }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
            if let (data, _) = try? await Self.fastSession.data(for: request),
               let meta = (try? JSONDecoder().decode(Response.self, from: data))?.chart.result?.first?.meta,
               let rate = meta.regularMarketPrice, rate > 0 {
                return (rate, meta.regularMarketTime.map { Date(timeIntervalSince1970: $0) })
            }
        }
        return nil
    }

    private func fetchECBFX() async -> Double? {
        struct Response: Decodable { let rates: [String: Double] }
        guard let url = URL(string: "https://api.frankfurter.dev/v1/latest?base=EUR&symbols=INR"),
              let (data, _) = try? await Self.fastSession.data(from: url),
              let rate = (try? JSONDecoder().decode(Response.self, from: data))?.rates["INR"], rate > 0
        else { return nil }
        return rate
    }

    private nonisolated struct PricePoint: Sendable {
        let timestamp: TimeInterval
        let close: Double
    }

    private nonisolated struct HistorySeries: Sendable {
        let regularMarketPrice: Double?
        let points: [PricePoint]
    }

    @concurrent
    private nonisolated func fetchDailyHistory(symbol: String, range: String, interval: String = "1d") async -> HistorySeries? {
        let encoded = symbol.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? symbol
        guard let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encoded)?interval=\(interval)&range=\(range)") else {
            return nil
        }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        do {
            let (data, _) = try await Self.fastSession.data(for: req)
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

            let parsedMetaPrice: Double? = {
                if let d = meta["regularMarketPrice"] as? Double, d.isFinite, d > 0 { return d }
                if let n = meta["regularMarketPrice"] as? NSNumber {
                    let v = n.doubleValue
                    if v.isFinite, v > 0 { return v }
                }
                return nil
            }()
            let latestPrice = parsedMetaPrice ?? points.last!.close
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
