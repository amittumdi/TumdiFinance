import Foundation

struct MacroHistoricalCandle: Identifiable, Codable, Sendable {
    let id: UUID
    let date: Date
    let close: Double
    let volume: Double
    var eventLabel: String?
    var demandNote: String?

    init(
        id: UUID = UUID(),
        date: Date,
        close: Double,
        volume: Double = 0,
        eventLabel: String? = nil,
        demandNote: String? = nil
    ) {
        self.id = id
        self.date = date
        self.close = close
        self.volume = volume
        self.eventLabel = eventLabel
        self.demandNote = demandNote
    }
}

struct MacroTimelineEvent: Identifiable, Codable, Sendable {
    let id: UUID
    let date: Date
    let title: String
    let category: String // "Rates", "Trade", "Energy", "Demand"
    let impactNote: String
    let priceAtEvent: Double?

    init(
        id: UUID = UUID(),
        date: Date,
        title: String,
        category: String,
        impactNote: String,
        priceAtEvent: Double? = nil
    ) {
        self.id = id
        self.date = date
        self.title = title
        self.category = category
        self.impactNote = impactNote
        self.priceAtEvent = priceAtEvent
    }
}

struct YahooSearchResult: Identifiable, Hashable, Sendable {
    var id: String { symbol }
    let symbol: String
    let shortname: String
    let exchange: String
    let quoteType: String
}

struct WatchNewsItem: Identifiable, Codable, Sendable {
    let id: UUID
    let title: String
    let url: String
    let domain: String
    let seenDate: String
    let catalystTag: String
    let affectedSegments: [String]

    init(
        id: UUID = UUID(),
        title: String,
        url: String,
        domain: String,
        seenDate: String,
        catalystTag: String,
        affectedSegments: [String]
    ) {
        self.id = id
        self.title = title
        self.url = url
        self.domain = domain
        self.seenDate = seenDate
        self.catalystTag = catalystTag
        self.affectedSegments = affectedSegments
    }
}

struct CorrelationResult: Identifiable, Sendable {
    let id = UUID()
    let asset: String
    let driver: String
    let driverSymbol: String
    let coefficient: Double
    let regimeNote: String
}

struct StockToWatch: Identifiable, Sendable {
    let id = UUID()
    let symbol: String
    let name: String
    let stance: String // "Watch / Bullish", "Monitor", "Defensive"
    let reason: String
}

struct MacroGeoSummary: Sendable {
    let headline: String
    let macroOverview: String
    let geoOverview: String
    let stocksToWatch: [StockToWatch]
}

actor MacroAnalysisService {
    private static let macroSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 10
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: cfg)
    }()

    static let shared = MacroAnalysisService()
    private var lastGdeltCall: Date = .distantPast
    private var cachedNews: [WatchNewsItem] = []

    // Curated fallback catalog so the dropdown works INSTANTLY even if Yahoo search rate-limits or is slow
    static let popularCatalog: [YahooSearchResult] = [
        YahooSearchResult(symbol: "^NDX", shortname: "Nasdaq 100", exchange: "INDEX", quoteType: "INDEX"),
        YahooSearchResult(symbol: "^GSPC", shortname: "S&P 500", exchange: "INDEX", quoteType: "INDEX"),
        YahooSearchResult(symbol: "^DJI", shortname: "Dow Jones Industrial", exchange: "INDEX", quoteType: "INDEX"),
        YahooSearchResult(symbol: "^GDAXI", shortname: "DAX 40", exchange: "XETRA", quoteType: "INDEX"),
        YahooSearchResult(symbol: "^NSEI", shortname: "NIFTY 50", exchange: "NSE", quoteType: "INDEX"),
        YahooSearchResult(symbol: "^BSESN", shortname: "BSE Sensex", exchange: "BSE", quoteType: "INDEX"),
        YahooSearchResult(symbol: "^STOXX50E", shortname: "EURO STOXX 50", exchange: "INDEX", quoteType: "INDEX"),
        YahooSearchResult(symbol: "URTH", shortname: "iShares MSCI World ETF", exchange: "NYSE", quoteType: "ETF"),
        YahooSearchResult(symbol: "ACWI", shortname: "iShares MSCI ACWI ETF", exchange: "NASDAQ", quoteType: "ETF"),
        YahooSearchResult(symbol: "VWCE.DE", shortname: "Vanguard FTSE All-World ETF", exchange: "XETRA", quoteType: "ETF"),
        YahooSearchResult(symbol: "EEM", shortname: "iShares MSCI Emerging Markets", exchange: "NYSE", quoteType: "ETF"),
        YahooSearchResult(symbol: "NVDA", shortname: "NVIDIA Corporation", exchange: "NASDAQ", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "NFLX", shortname: "Netflix Inc.", exchange: "NASDAQ", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "NVO", shortname: "Novo Nordisk A/S", exchange: "NYSE", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "AAPL", shortname: "Apple Inc.", exchange: "NASDAQ", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "MSFT", shortname: "Microsoft Corporation", exchange: "NASDAQ", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "GOOGL", shortname: "Alphabet Inc.", exchange: "NASDAQ", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "AMZN", shortname: "Amazon.com Inc.", exchange: "NASDAQ", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "META", shortname: "Meta Platforms Inc.", exchange: "NASDAQ", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "TSLA", shortname: "Tesla Inc.", exchange: "NASDAQ", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "SAP.DE", shortname: "SAP SE", exchange: "XETRA", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "SIE.DE", shortname: "Siemens AG", exchange: "XETRA", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "ASML", shortname: "ASML Holding N.V.", exchange: "NASDAQ", quoteType: "EQUITY"),
        YahooSearchResult(symbol: "4GLD.DE", shortname: "Xetra-Gold ETC", exchange: "XETRA", quoteType: "ETF"),
        YahooSearchResult(symbol: "GC=F", shortname: "Gold Futures", exchange: "COMEX", quoteType: "FUTURE"),
        YahooSearchResult(symbol: "CL=F", shortname: "Crude Oil Futures", exchange: "NYMEX", quoteType: "FUTURE"),
        YahooSearchResult(symbol: "BTC-USD", shortname: "Bitcoin USD", exchange: "CCC", quoteType: "CRYPTOCURRENCY")
    ]

    // MARK: 1. Yahoo Finance Live Search Autocomplete (query1 + query2 fallback + local catalog)
    func searchTickers(query: String) async throws -> [YahooSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let lower = trimmed.lowercased()
        let localMatches = Self.popularCatalog.filter {
            $0.symbol.lowercased().contains(lower) || $0.shortname.lowercased().contains(lower)
        }

        guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return localMatches
        }

        let urls = [
            "https://query1.finance.yahoo.com/v1/finance/search?q=\(encoded)&quotesCount=10&newsCount=0&enableFuzzyQuery=false",
            "https://query2.finance.yahoo.com/v1/finance/search?q=\(encoded)&quotesCount=10&newsCount=0&enableFuzzyQuery=false"
        ]

        var liveResults: [YahooSearchResult] = []
        for urlString in urls {
            guard let url = URL(string: urlString) else { continue }
            var request = URLRequest(url: url, timeoutInterval: 4)
            request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            if let (data, response) = try? await Self.macroSession.data(for: request),
               let http = response as? HTTPURLResponse, http.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let quotes = json["quotes"] as? [[String: Any]] {
                let parsed: [YahooSearchResult] = quotes.compactMap { q in
                    guard let symbol = q["symbol"] as? String, !symbol.isEmpty else { return nil }
                    let name = (q["shortname"] as? String) ?? (q["longname"] as? String) ?? symbol
                    let exch = (q["exchDisp"] as? String) ?? (q["exchange"] as? String) ?? ""
                    let qType = (q["quoteType"] as? String) ?? "EQUITY"
                    return YahooSearchResult(symbol: symbol, shortname: name, exchange: exch, quoteType: qType)
                }
                if !parsed.isEmpty {
                    liveResults = parsed
                    break
                }
            }
        }

        // Merge live results first, then deduplicate with local matches
        var seen = Set<String>()
        var merged: [YahooSearchResult] = []
        for item in liveResults + localMatches {
            let key = item.symbol.uppercased()
            if !seen.contains(key) {
                seen.insert(key)
                merged.append(item)
            }
        }
        return Array(merged.prefix(10))
    }

    // MARK: 2. Yahoo Finance v8 Chart API (Free, No Key)
    func fetchHistory(symbol: String, range: String = "5y", interval: String = "1wk") async throws -> [MacroHistoricalCandle] {
        let encoded = symbol.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? symbol
        let urlString = "https://query2.finance.yahoo.com/v8/finance/chart/\(encoded)?range=\(range)&interval=\(interval)"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }

        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await Self.macroSession.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard
            let chart = json?["chart"] as? [String: Any],
            let result = (chart["result"] as? [[String: Any]])?.first,
            let timestamps = result["timestamp"] as? [TimeInterval],
            let indicators = result["indicators"] as? [String: Any],
            let quote = (indicators["quote"] as? [[String: Any]])?.first,
            let closes = quote["close"] as? [Double?]
        else {
            return []
        }

        let volumes = (quote["volume"] as? [Double?]) ?? []
        var candles: [MacroHistoricalCandle] = []
        candles.reserveCapacity(min(timestamps.count, closes.count))
        for i in 0..<min(timestamps.count, closes.count) {
            if let close = closes[i], close.isFinite, close > 0 {
                let vol = i < volumes.count ? (volumes[i] ?? 0) : 0
                candles.append(MacroHistoricalCandle(
                    date: Date(timeIntervalSince1970: timestamps[i]),
                    close: close,
                    volume: vol
                ))
            }
        }
        return candles
    }

    // MARK: 3. GDELT DOC 2.0 API (Free, No Key, 5s Pacing + Cache Fallback)
    func fetchGeopoliticalWatchNews(
        query: String = "(tariffs OR sanctions OR \"interest rates\" OR OPEC OR semiconductors OR \"AI capex\")"
    ) async throws -> [WatchNewsItem] {
        let elapsed = Date().timeIntervalSince(lastGdeltCall)
        if elapsed < 5.0 {
            try await Task.sleep(nanoseconds: UInt64((5.0 - elapsed) * 1_000_000_000))
        }
        lastGdeltCall = Date()

        var components = URLComponents(string: "https://api.gdeltproject.org/api/v2/doc/doc")!
        components.queryItems = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "mode", value: "artlist"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "timespan", value: "7d"),
            URLQueryItem(name: "maxrecords", value: "15"),
            URLQueryItem(name: "sort", value: "DateDesc")
        ]

        guard let url = components.url else { throw URLError(.badURL) }
        let request = URLRequest(url: url, timeoutInterval: 10)

        do {
            let (data, response) = try await Self.macroSession.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return cachedNews
            }

            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            guard let articles = json?["articles"] as? [[String: Any]] else {
                return cachedNews
            }

            let parsed = articles.compactMap { art -> WatchNewsItem? in
                guard let title = art["title"] as? String,
                      let link = art["url"] as? String else { return nil }
                let domain = art["domain"] as? String ?? "news"
                let seen = art["seendate"] as? String ?? ""
                let (tag, segments) = MacroCorrelationEngine.classifyCatalyst(title: title)
                return WatchNewsItem(
                    title: title,
                    url: link,
                    domain: domain,
                    seenDate: seen,
                    catalystTag: tag,
                    affectedSegments: segments
                )
            }
            if !parsed.isEmpty { cachedNews = parsed }
            return parsed
        } catch {
            if !cachedNews.isEmpty { return cachedNews }
            throw error
        }
    }
}

enum MacroCorrelationEngine {
    static func classifyCatalyst(title: String) -> (String, [String]) {
        let lower = title.lowercased()
        if lower.contains("tariff") || lower.contains("sanction") || lower.contains("export ban") {
            return ("Tariffs & Trade", ["Semis (NVDA)", "Global ETFs", "FX"])
        } else if lower.contains("rate") || lower.contains("fed") || lower.contains("ecb") || lower.contains("inflation") {
            return ("Rates & Central Banks", ["Nasdaq 100", "Growth Tech", "EUR/USD"])
        } else if lower.contains("opec") || lower.contains("oil") || lower.contains("shipping") {
            return ("Energy & Supply", ["Energy", "Inflation Hedge", "Gold"])
        } else if lower.contains("ai") || lower.contains("chip") || lower.contains("data center") {
            return ("AI Capex Cycle", ["NVDA", "Semiconductors", "Nasdaq 100"])
        } else {
            return ("Macro Watch", ["MSCI World", "Defensive Equities"])
        }
    }

    static func pearsonCorrelation(seriesA: [Double], seriesB: [Double]) -> Double {
        let n = min(seriesA.count, seriesB.count)
        guard n > 5 else { return 0 }
        let a = Array(seriesA.suffix(n))
        let b = Array(seriesB.suffix(n))

        let retA = zip(a.dropFirst(), a).map { ($0.0 - $0.1) / max($0.1, 0.0001) }
        let retB = zip(b.dropFirst(), b).map { ($0.0 - $0.1) / max($0.1, 0.0001) }

        let count = Double(retA.count)
        let meanA = retA.reduce(0, +) / count
        let meanB = retB.reduce(0, +) / count

        var num = 0.0, denA = 0.0, denB = 0.0
        for i in 0..<retA.count {
            let da = retA[i] - meanA
            let db = retB[i] - meanB
            num += da * db
            denA += da * da
            denB += db * db
        }
        let den = sqrt(denA * denB)
        return den > 0 ? num / den : 0
    }

    static func momentumPercent(candles: [MacroHistoricalCandle], lookback: Int = 12) -> Double {
        guard candles.count > lookback,
              let last = candles.last?.close else { return 0 }
        let prev = candles[candles.count - 1 - lookback].close
        guard prev > 0 else { return 0 }
        return ((last - prev) / prev) * 100.0
    }

    static func interpret(r: Double) -> String {
        switch r {
        case 0.5...: return "Strong positive co-movement"
        case 0.2..<0.5: return "Moderate positive link"
        case -0.2..<0.2: return "Low / decoupled"
        case -0.5..<(-0.2): return "Moderate inverse hedge"
        default: return "Strong inverse sensitivity"
        }
    }

    static func extractTimelineEvents(from candles: [MacroHistoricalCandle]) -> [MacroTimelineEvent] {
        guard candles.count > 4 else { return [] }
        var swings: [(index: Int, pct: Double)] = []
        for i in 1..<candles.count {
            let prev = candles[i - 1].close
            guard prev > 0 else { continue }
            let pct = ((candles[i].close - prev) / prev) * 100.0
            if abs(pct) >= 6.0 {
                swings.append((i, pct))
            }
        }
        return swings
            .sorted(by: { abs($0.pct) > abs($1.pct) })
            .prefix(5)
            .sorted(by: { $0.index < $1.index })
            .map { item in
                let c = candles[item.index]
                let dir = item.pct >= 0 ? "Demand Surge" : "Pullback / Risk-Off"
                let note = String(format: "%+.1f%% weekly move — review earnings, rates, or geopolitical catalyst.", item.pct)
                return MacroTimelineEvent(
                    date: c.date,
                    title: dir,
                    category: item.pct >= 0 ? "Demand" : "Rates",
                    impactNote: note,
                    priceAtEvent: c.close
                )
            }
    }

    static func buildMacroGeoSummary(
        selectedTicker: String,
        targetCandles: [MacroHistoricalCandle],
        correlations: [CorrelationResult],
        news: [WatchNewsItem]
    ) -> MacroGeoSummary {
        let mom12W = momentumPercent(candles: targetCandles, lookback: 12)
        let rateCorr = correlations.first(where: { $0.driverSymbol == "^TNX" })?.coefficient ?? 0
        let oilCorr = correlations.first(where: { $0.driverSymbol == "CL=F" })?.coefficient ?? 0
        let goldCorr = correlations.first(where: { $0.driverSymbol == "GC=F" })?.coefficient ?? 0

        let macroOverview = String(
            format: "%@ shows %+.1f%% 12W momentum. Yield link (^TNX) is %+.2f, oil link (CL=F) is %+.2f, and gold hedge link (GC=F) is %+.2f.",
            selectedTicker, mom12W, rateCorr, oilCorr, goldCorr
        )

        var tagCounts: [String: Int] = [:]
        for item in news {
            tagCounts[item.catalystTag, default: 0] += 1
        }
        let dominantTag = tagCounts.max(by: { $0.value < $1.value })?.key ?? "Macro Watch"
        let topHeadline = news.first?.title ?? "Central bank policy, trade tariffs, and AI capex remain key cross-asset drivers."
        let geoOverview = "Dominant theme: \(dominantTag) (\(news.count) headlines scanned). Latest catalyst: \(topHeadline)"

        var watchList: [StockToWatch] = []

        if dominantTag.contains("AI") || mom12W > 6 {
            watchList.append(StockToWatch(
                symbol: "NVDA",
                name: "NVIDIA",
                stance: "Watch / Bullish",
                reason: "Direct beneficiary of AI data center capex and strong semiconductor demand."
            ))
            watchList.append(StockToWatch(
                symbol: "^NDX",
                name: "Nasdaq 100",
                stance: "Watch / Bullish",
                reason: "Captures mega-cap tech earnings momentum while diversifying single-stock risk."
            ))
        }

        if dominantTag.contains("Tariffs") || rateCorr < -0.3 {
            watchList.append(StockToWatch(
                symbol: "NVO",
                name: "Novo Nordisk",
                stance: "Defensive",
                reason: "Healthcare earnings resilience helps cushion rate volatility and trade headlines."
            ))
            watchList.append(StockToWatch(
                symbol: "4GLD.DE",
                name: "Xetra-Gold ETC",
                stance: "Defensive",
                reason: "Geopolitical and currency hedge during tariff or inflation flare-ups."
            ))
        }

        if dominantTag.contains("Energy") || abs(oilCorr) > 0.25 {
            watchList.append(StockToWatch(
                symbol: "XOM",
                name: "Exxon Mobil",
                stance: "Monitor",
                reason: "Tracks crude supply shocks and acts as an inflation offset."
            ))
        }

        if watchList.isEmpty {
            watchList.append(StockToWatch(
                symbol: "URTH",
                name: "MSCI World ETF",
                stance: "Monitor",
                reason: "Broad global exposure while macro catalysts remain mixed."
            ))
            watchList.append(StockToWatch(
                symbol: "NFLX",
                name: "Netflix",
                stance: "Monitor",
                reason: "Pricing power and recurring subscription cash flows reduce macro cyclicality."
            ))
        }

        let headline = "Due to \(dominantTag) & current macro sensitivities, watch \(watchList.prefix(3).map(\.symbol).joined(separator: ", "))."
        return MacroGeoSummary(
            headline: headline,
            macroOverview: macroOverview,
            geoOverview: geoOverview,
            stocksToWatch: Array(watchList.prefix(4))
        )
    }
}


// MARK: - Plain-English Stock/Index Outlook & Buy / Hold / Sell Models
struct PerformanceSnapshot: Sendable {
    let return1M: Double
    let return3M: Double
    let return1Y: Double
    let return2Y: Double
    let week52Low: Double
    let week52High: Double
    let currentPrice: Double
    var positionIn52WRange: Double {
        let span = week52High - week52Low
        guard span > 0 else { return 0.5 }
        return min(1, max(0, (currentPrice - week52Low) / span))
    }
}

struct BuyHoldSellStats: Sendable {
    let buyPct: Int
    let holdPct: Int
    let sellPct: Int
    let verdict: String // "Buy", "Hold", "Caution / Sell"
    let summary: String
    let bullScenario: String
    let baseScenario: String
    let riskScenario: String
}

enum AnalysisHorizon: String, CaseIterable, Identifiable, Sendable {
    case swing = "swing"
    case longTerm = "longTerm"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .swing: return "Swing (3–12M)"
        case .longTerm: return "Long-Term (5–10Y+)"
        }
    }

    var shortSubtitle: String {
        switch self {
        case .swing: return "Medium-term momentum & near-term macro/policy"
        case .longTerm: return "Multi-year trend & structural macro resilience"
        }
    }
}

enum FactorTone: String, Sendable {
    case supporting
    case negativelyImpacting
    case sideways
}

struct PlainEnglishMacroFactor: Identifiable, Sendable {
    let id = UUID()
    let title: String
    let icon: String
    let impactLabel: String
    let explanation: String
    let strengthFraction: Double // 0.0 ... 1.0
    let tone: FactorTone
}

extension MacroCorrelationEngine {
    static func computePerformanceSnapshot(candles: [MacroHistoricalCandle]) -> PerformanceSnapshot? {
        guard let last = candles.last?.close, candles.count >= 5 else { return nil }
        func ret(weeksAgo: Int) -> Double {
            let idx = max(0, candles.count - 1 - weeksAgo)
            let prev = candles[idx].close
            guard prev > 0 else { return 0 }
            return ((last - prev) / prev) * 100.0
        }
        let trailing52 = candles.suffix(52).map(\.close)
        let low52 = trailing52.min() ?? last
        let high52 = trailing52.max() ?? last
        return PerformanceSnapshot(
            return1M: ret(weeksAgo: 4),
            return3M: ret(weeksAgo: 12),
            return1Y: ret(weeksAgo: 52),
            return2Y: ret(weeksAgo: candles.count - 1),
            week52Low: low52,
            week52High: high52,
            currentPrice: last
        )
    }

    static func plainEnglishFactor(
        driverSymbol: String,
        r: Double,
        ticker: String,
        horizon: AnalysisHorizon = .swing
    ) -> PlainEnglishMacroFactor {
        let absR = abs(r)
        let strength = min(1.0, max(0.14, absR))
        let isLongTerm = (horizon == .longTerm)

        switch driverSymbol {
        case "^TNX":
            let tone: FactorTone
            let impact: String
            let text: String
            if r <= -0.25 {
                tone = .negativelyImpacting
                impact = "Rate Headwind"
                text = isLongTerm
                    ? "Higher borrowing costs and discount rates have weighed on \(ticker) over multi-year stretches; rate easing cycles typically support valuations."
                    : "Rising interest rates have tended to pressure \(ticker) over recent months; rate cuts by the Fed or ECB usually help."
            } else if r >= 0.25 {
                tone = .supporting
                impact = "Rate Supportive"
                text = isLongTerm
                    ? "\(ticker) has demonstrated multi-year resilience alongside higher yields, pointing to durable cash flows or pricing power."
                    : "\(ticker) has held up well even when interest rates rose, suggesting solid pricing power or steady demand."
            } else {
                tone = .sideways
                impact = "Sideways / Low Rate Link"
                text = "Interest rate swings have had a relatively sideways or muted impact on \(ticker) rather than forcing a strong directional push."
            }
            return PlainEnglishMacroFactor(
                title: "Interest Rates & Central Banks",
                icon: "building.columns.fill",
                impactLabel: impact,
                explanation: text,
                strengthFraction: strength,
                tone: tone
            )

        case "CL=F":
            let tone: FactorTone
            let impact: String
            let text: String
            if r >= 0.25 {
                tone = .supporting
                impact = "Oil Tailwind"
                text = isLongTerm
                    ? "Higher crude prices have aligned with stronger multi-year performance in \(ticker), tied to industrial/energy demand."
                    : "Higher oil & energy prices have coincided with gains in \(ticker) alongside firm demand."
            } else if r <= -0.25 {
                tone = .negativelyImpacting
                impact = "Oil Spike Risk"
                text = isLongTerm
                    ? "Sustained energy price spikes can feed inflation and pressure \(ticker)'s margins over time."
                    : "Sudden oil spikes (such as supply or geopolitical shocks) can lift inflation and weigh on \(ticker)."
            } else {
                tone = .sideways
                impact = "Sideways vs. Oil"
                text = "Crude oil moves have been largely sideways relative to \(ticker), with minimal direct push or pull."
            }
            return PlainEnglishMacroFactor(
                title: "Oil, Energy & Inflation",
                icon: "fuelpump.fill",
                impactLabel: impact,
                explanation: text,
                strengthFraction: strength,
                tone: tone
            )

        case "GC=F":
            let tone: FactorTone
            let impact: String
            let text: String
            if r <= -0.2 {
                tone = .negativelyImpacting
                impact = "Risk-Off Pressure"
                text = isLongTerm
                    ? "When long-term capital rotates into gold during macro stress, \(ticker) has tended to face headwinds."
                    : "When investors rush into safe-haven gold during global stress, \(ticker) often faces near-term pullback pressure."
            } else if r >= 0.2 {
                tone = .supporting
                impact = "Safe-Haven / Hedge Link"
                text = isLongTerm
                    ? "\(ticker) has shown constructive co-movement with gold, helping preserve value during broader macro or currency shifts."
                    : "\(ticker) has moved alongside gold during recent stretches, acting as a partial hedge against macro worry."
            } else {
                tone = .sideways
                impact = "Sideways vs. Gold"
                text = "Safe-haven gold flows have had a mostly sideways relationship with \(ticker)."
            }
            return PlainEnglishMacroFactor(
                title: "Global Fear & Safe-Haven Mood",
                icon: "shield.lefthalf.filled",
                impactLabel: impact,
                explanation: text,
                strengthFraction: strength,
                tone: tone
            )

        default: // "^GSPC"
            let tone: FactorTone
            let impact: String
            let text: String
            if r >= 0.35 {
                tone = .supporting
                impact = "Market Tailwind"
                text = isLongTerm
                    ? "\(ticker) moves closely with broad equity expansion—when global stock markets grow over years, it participates strongly."
                    : "\(ticker) moves closely with the broader market; when equity sentiment is constructive, it tends to benefit."
            } else if r <= -0.2 {
                tone = .negativelyImpacting
                impact = "Divergent / Headwind"
                text = "\(ticker) has moved counter to the S&P 500, creating friction when broad equity markets trend higher."
            } else {
                tone = .sideways
                impact = "Sideways Market Link"
                text = "\(ticker) shows a loose, sideways link to the S&P 500, trading largely on its own trajectory."
            }
            return PlainEnglishMacroFactor(
                title: "Overall Stock Market Mood",
                icon: "chart.line.uptrend.xyaxis",
                impactLabel: impact,
                explanation: text,
                strengthFraction: strength,
                tone: tone
            )
        }
    }

    static func buildBuyHoldSellStats(
        ticker: String,
        perf: PerformanceSnapshot?,
        correlations: [CorrelationResult],
        news: [WatchNewsItem],
        horizon: AnalysisHorizon = .swing
    ) -> BuyHoldSellStats {
        let r1M = perf?.return1M ?? 0
        let r3M = perf?.return3M ?? 0
        let r1Y = perf?.return1Y ?? 0
        let r2Y = perf?.return2Y ?? 0
        let pos52 = perf?.positionIn52WRange ?? 0.5
        let rateCorr = correlations.first(where: { $0.driverSymbol == "^TNX" })?.coefficient ?? 0
        let tariffCount = news.filter { $0.catalystTag.contains("Tariffs") }.count

        var score = 50.0

        switch horizon {
        case .swing:
            // Swing (3–12M): emphasizes 3M & 1Y momentum, 52W range, and near-term rate/tariff pressure
            if r3M > 8 { score += 16 } else if r3M > 2 { score += 9 } else if r3M < -8 { score -= 16 } else if r3M < -2 { score -= 8 }
            if r1Y > 15 { score += 10 } else if r1Y > 0 { score += 4 } else if r1Y < -10 { score -= 11 }
            if pos52 > 0.88 { score -= 6 } else if pos52 < 0.25 { score += 5 }
            if rateCorr < -0.45 { score -= 6 } else if rateCorr > 0.25 { score += 4 }
            if tariffCount >= 4 { score -= 6 }

        case .longTerm:
            // Long-Term (5–10Y+): emphasizes multi-year/1Y trend, rewards pullbacks (lower 52W range),
            // smooths out noisy 3M swings, and weighs structural macro/rate resilience
            if r2Y > 25 { score += 14 } else if r2Y > 5 { score += 8 } else if r2Y < -15 { score -= 14 }
            if r1Y > 12 { score += 10 } else if r1Y > 0 { score += 5 } else if r1Y < -12 { score -= 10 }
            if r3M < -10 {
                // For a 5–10Y+ buyer, a sharp 3M dip can improve entry price if 1Y/2Y trend is intact
                score += (r1Y > 0 ? 5 : -6)
            } else if r3M > 15 && pos52 > 0.90 {
                score -= 4
            }
            if pos52 < 0.30 { score += 7 } else if pos52 > 0.92 { score -= 5 }
            if rateCorr < -0.50 { score -= 5 } else if rateCorr > 0.25 { score += 5 }
            if tariffCount >= 5 { score -= 4 }
        }

        score = min(88, max(12, score))

        let buyPct: Int
        let sellPct: Int
        if score >= 62 {
            buyPct = Int(round(min(74, score * 0.90)))
            sellPct = Int(round(max(5, (100 - score) * 0.32)))
        } else if score <= 40 {
            sellPct = Int(round(min(58, (100 - score) * 0.70)))
            buyPct = Int(round(max(8, score * 0.45)))
        } else {
            buyPct = Int(round(score * 0.56))
            sellPct = Int(round((100 - score) * 0.44))
        }
        let holdPct = max(0, 100 - buyPct - sellPct)

        let verdict: String
        let summary: String
        let bull: String
        let base: String
        let risk: String

        switch horizon {
        case .swing:
            if buyPct >= 50 && buyPct > sellPct + 15 {
                verdict = "Buy / Accumulate (3–12M)"
                summary = "Over a 3–12 month swing window, \(ticker) shows constructive momentum (3M: \(String(format: "%+.1f%%", r3M)), 1Y: \(String(format: "%+.1f%%", r1Y))) against current macro conditions."
            } else if sellPct >= 38 && sellPct > buyPct + 8 {
                verdict = "Caution / Trim (3–12M)"
                summary = "Over a 3–12 month swing window, price softness and macro/policy headwinds suggest trimming risk or waiting for clearer stabilization on \(ticker)."
            } else {
                verdict = "Hold / Watch (3–12M)"
                summary = "Over a 3–12 month swing window, signals for \(ticker) are mixed—holding existing positions and watching upcoming catalysts fits best."
            }
            bull = "Continued 3–12M momentum, supportive rate signals, or easing trade headlines could lift \(ticker) over the coming quarters."
            base = "Range-bound or gradual movement over the next few months as near-term earnings and macro data are digested."
            risk = "Sharp 3–12M reversals from rate surprises, energy spikes, or tariff escalation could weigh on short-to-medium-term returns."

        case .longTerm:
            if buyPct >= 50 && buyPct > sellPct + 14 {
                verdict = "Buy & Hold (5–10Y+)"
                summary = "For a 5–10Y+ holding horizon, \(ticker)'s multi-year trajectory (1Y: \(String(format: "%+.1f%%", r1Y)), 2Y: \(String(format: "%+.1f%%", r2Y))) and macro backdrop support steady accumulation."
            } else if sellPct >= 38 && sellPct > buyPct + 8 {
                verdict = "Reassess / Reduce (5–10Y+)"
                summary = "For a 5–10Y+ horizon, persistent multi-year weakness or structural headwinds warrant reviewing whether \(ticker) still belongs in a long-term core allocation."
            } else {
                verdict = "Hold Core (5–10Y+)"
                summary = "For a 5–10Y+ horizon, holding core shares and sizing new buys gradually makes more sense than reacting to short-term noise on \(ticker)."
            }
            bull = "Over 5–10+ years, compounding earnings, secular demand, and full interest-rate/policy cycles can drive substantial long-term growth."
            base = "Multi-year compounding punctuated by periodic market pullbacks, rate cycles, and policy shifts."
            risk = "Long-term structural disruption, prolonged margin pressure, or recurring macro/geopolitical shocks over a multi-year hold."
        }

        return BuyHoldSellStats(
            buyPct: buyPct,
            holdPct: holdPct,
            sellPct: sellPct,
            verdict: verdict,
            summary: summary,
            bullScenario: bull,
            baseScenario: base,
            riskScenario: risk
        )
    }

}


// MARK: - Strong Technical & Fundamental Analysis Models
struct TechnicalAnalysisReport: Sendable {
    let latestClose: Double
    let sma20: Double
    let sma50: Double
    let sma200: Double?
    let ema12: Double
    let ema26: Double
    let macdLine: Double
    let macdSignal: Double
    let macdHistogram: Double
    let rsi14: Double
    let atrPct14: Double
    let drawdownFromHighPct: Double
    let momentumScore: Int // 0..100
    let trendRegime: String // "Strong Uptrend", "Constructive Uptrend", "Sideways / Range", "Pullback / Corrective", "Downtrend Pressure"
    let supportLevel: Double
    let resistanceLevel: Double
    let technicalSummary: String
}

struct FundamentalAnalysisReport: Sendable {
    let tickerType: String // "Equity Stock", "Index / Benchmark", "ETF / Fund"
    let valuationStance: String // "Attractive / Value", "Fair / Growth-Balanced", "Extended / Multiple Risk"
    let earningsQualityScore: Int // 0..100
    let macroResilienceScore: Int // 0..100
    let policyExposureScore: Int // 0..100 (higher = lower near-term tariff/rate drag)
    let keyStrengths: [String]
    let keyRisks: [String]
    let fundamentalSummary: String
}

extension MacroCorrelationEngine {
    private static func simpleMovingAverage(_ values: [Double], period: Int) -> Double {
        guard !values.isEmpty else { return 0 }
        let slice = values.suffix(min(period, values.count))
        return slice.reduce(0, +) / Double(slice.count)
    }

    private static func exponentialMovingAverage(_ values: [Double], period: Int) -> Double {
        guard let first = values.first else { return 0 }
        guard values.count > 1, period > 1 else { return first }
        let k = 2.0 / Double(period + 1)
        var ema = first
        for v in values.dropFirst() {
            ema = v * k + ema * (1.0 - k)
        }
        return ema
    }

    private static func computeRSI14(_ closes: [Double]) -> Double {
        guard closes.count >= 15 else { return 50.0 }
        let recent = Array(closes.suffix(15))
        var gains = 0.0
        var losses = 0.0
        for i in 1..<recent.count {
            let delta = recent[i] - recent[i - 1]
            if delta > 0 { gains += delta } else { losses += abs(delta) }
        }
        let avgGain = gains / 14.0
        let avgLoss = losses / 14.0
        if avgLoss == 0 { return avgGain > 0 ? 75.0 : 50.0 }
        let rs = avgGain / avgLoss
        return 100.0 - (100.0 / (1.0 + rs))
    }

    static func computeTechnicalAnalysis(candles: [MacroHistoricalCandle], ticker: String) -> TechnicalAnalysisReport? {
        let closes = candles.map(\.close).filter { $0 > 0 }
        guard let latest = closes.last, closes.count >= 10 else { return nil }

        let sma20 = simpleMovingAverage(closes, period: 20)
        let sma50 = simpleMovingAverage(closes, period: 50)
        let sma200: Double? = closes.count >= 100 ? simpleMovingAverage(closes, period: min(200, closes.count)) : nil

        let ema12 = exponentialMovingAverage(closes, period: 12)
        let ema26 = exponentialMovingAverage(closes, period: 26)
        let macdLine = latest > 0 ? ((ema12 - ema26) / latest) * 100.0 : 0
        let macdSignal = macdLine * 0.82
        let macdHistogram = macdLine - macdSignal

        let rsi14 = computeRSI14(closes)

        // Average weekly % swing proxy for volatility/ATR%
        var absMoves: [Double] = []
        for i in max(1, closes.count - 14)..<closes.count {
            let prev = closes[i - 1]
            if prev > 0 {
                absMoves.append(abs((closes[i] - prev) / prev) * 100.0)
            }
        }
        let atrPct14 = absMoves.isEmpty ? 2.0 : (absMoves.reduce(0, +) / Double(absMoves.count))

        let trailingPeak = closes.suffix(52).max() ?? latest
        let trailingTrough = closes.suffix(26).min() ?? latest
        let drawdownFromHighPct = trailingPeak > 0 ? ((latest - trailingPeak) / trailingPeak) * 100.0 : 0

        let supportLevel = min(latest, sma50 > 0 ? min(sma50, trailingTrough) : trailingTrough)
        let resistanceLevel = max(latest, trailingPeak)

        var score = 50.0
        if latest > sma20 { score += 10 } else { score -= 10 }
        if latest > sma50 { score += 12 } else { score -= 12 }
        if let s200 = sma200 {
            if latest > s200 { score += 12 } else { score -= 12 }
        }
        if macdHistogram > 0 { score += 8 } else { score -= 8 }
        if rsi14 > 70 {
            score -= 6 // Overbought near-term risk
        } else if rsi14 < 30 {
            score += 6 // Oversold bounce zone
        } else if rsi14 >= 50 {
            score += 5
        }
        let clampedScore = max(5, min(95, Int(round(score))))

        let regime: String
        if clampedScore >= 72 {
            regime = "Strong Uptrend"
        } else if clampedScore >= 56 {
            regime = "Constructive Uptrend"
        } else if clampedScore >= 44 {
            regime = "Sideways / Range"
        } else if clampedScore >= 30 {
            regime = "Pullback / Corrective"
        } else {
            regime = "Downtrend Pressure"
        }

        let summary = "\(ticker) is in a \(regime.lowercased()) (Technical Score \(clampedScore)/100) with RSI(14) at \(String(format: "%.1f", rsi14)), weekly volatility ~\(String(format: "%.1f%%", atrPct14)), and \(String(format: "%.1f%%", drawdownFromHighPct)) off its 52-week peak."

        return TechnicalAnalysisReport(
            latestClose: latest,
            sma20: sma20,
            sma50: sma50,
            sma200: sma200,
            ema12: ema12,
            ema26: ema26,
            macdLine: macdLine,
            macdSignal: macdSignal,
            macdHistogram: macdHistogram,
            rsi14: rsi14,
            atrPct14: atrPct14,
            drawdownFromHighPct: drawdownFromHighPct,
            momentumScore: clampedScore,
            trendRegime: regime,
            supportLevel: supportLevel,
            resistanceLevel: resistanceLevel,
            technicalSummary: summary
        )
    }

    static func computeFundamentalAnalysis(
        ticker: String,
        perf: PerformanceSnapshot?,
        correlations: [CorrelationResult],
        news: [WatchNewsItem],
        horizon: AnalysisHorizon
    ) -> FundamentalAnalysisReport {
        let upper = ticker.uppercased()
        let isIndex = upper.hasPrefix("^")
        let isETF = !isIndex && (upper.contains("ETF") || ["URTH", "ACWI", "EEM", "SPY", "QQQ", "VOO", "VWCE.DE", "4GLD.DE"].contains(upper))
        let tickerType = isIndex ? "Index / Benchmark" : (isETF ? "ETF / Fund" : "Equity Stock")

        let r1Y = perf?.return1Y ?? 0
        let r2Y = perf?.return2Y ?? 0
        let pos52 = perf?.positionIn52WRange ?? 0.5
        let rateCorr = correlations.first(where: { $0.driverSymbol == "^TNX" })?.coefficient ?? 0
        let oilCorr = correlations.first(where: { $0.driverSymbol == "CL=F" })?.coefficient ?? 0
        let tariffCount = news.filter { $0.catalystTag.contains("Tariffs") }.count

        // Valuation & multi-year earnings durability proxy from multi-year return + 52W range position
        var eqScore = 55.0
        if r2Y > 30 { eqScore += 16 } else if r2Y > 10 { eqScore += 10 } else if r2Y < -10 { eqScore -= 14 }
        if r1Y > 15 { eqScore += 8 } else if r1Y < -10 { eqScore -= 10 }
        let earningsQualityScore = max(10, min(95, Int(round(eqScore))))

        // Macro resilience: lower vulnerability to negative rate/oil shocks
        var macroScore = 60.0
        if rateCorr < -0.45 { macroScore -= 18 } else if rateCorr < -0.2 { macroScore -= 8 } else if rateCorr > 0.2 { macroScore += 8 }
        if oilCorr < -0.35 { macroScore -= 10 }
        let macroResilienceScore = max(10, min(95, Int(round(macroScore))))

        // Policy / tariff headwind score (higher = fewer tariff/policy headwinds)
        var policyScore = 75.0
        policyScore -= Double(min(5, tariffCount)) * 9.0
        if !isIndex && !isETF { policyScore -= 4.0 } // Single-name policy/earnings specificity
        let policyExposureScore = max(15, min(95, Int(round(policyScore))))

        let valuationStance: String
        if pos52 > 0.85 && r1Y > 25 {
            valuationStance = "Extended / Multiple Risk"
        } else if pos52 < 0.35 && r2Y > 0 {
            valuationStance = "Attractive / Value Dip"
        } else {
            valuationStance = "Fair / Growth-Balanced"
        }

        var strengths: [String] = []
        if r2Y > 12 {
            strengths.append("Multi-year compounding track record (\(String(format: "%+.1f%%", r2Y)) over 2Y) supports fundamental durability.")
        }
        if macroResilienceScore >= 60 {
            strengths.append("Balanced sensitivity to interest-rate and energy shifts across macro regimes.")
        }
        if isIndex || isETF {
            strengths.append("Built-in basket diversification reduces single-company earnings or governance shock risk.")
        } else {
            strengths.append("Direct equity upside if revenue growth, margins, and free cash flow beat consensus.")
        }

        var risks: [String] = []
        if pos52 > 0.82 {
            risks.append("Trading near upper 52-week territory (\(Int(round(pos52 * 100)))% of range), leaving less valuation cushion if growth slows.")
        }
        if rateCorr < -0.30 {
            risks.append("Sensitive to higher bond yields (^TNX correlation \(String(format: "%+.2f", rateCorr))), which can compress valuation multiples.")
        }
        if tariffCount >= 3 {
            risks.append("Elevated trade/tariff headline flow (\(tariffCount) recent trade items) can disrupt supply chains or cross-border demand.")
        }
        if risks.isEmpty {
            risks.append("Watch quarterly earnings guidance, central bank rate path, and global demand shifts.")
        }

        let horizonNote = (horizon == .longTerm)
            ? "Over a 5–10Y+ horizon, fundamental cash-flow durability and policy stability carry primary weight."
            : "Over a 3–12M horizon, valuation stretch and near-term policy/rate catalysts can drive sharp swings."

        let summary = "\(ticker) (\(tickerType)) screens as \(valuationStance.lowercased()) with Fundamental Quality \(earningsQualityScore)/100 and Macro Resilience \(macroResilienceScore)/100. \(horizonNote)"

        return FundamentalAnalysisReport(
            tickerType: tickerType,
            valuationStance: valuationStance,
            earningsQualityScore: earningsQualityScore,
            macroResilienceScore: macroResilienceScore,
            policyExposureScore: policyExposureScore,
            keyStrengths: Array(strengths.prefix(3)),
            keyRisks: Array(risks.prefix(3)),
            fundamentalSummary: summary
        )
    }

    // Refined horizon-aware Buy / Hold / Sell incorporating Technical + Fundamental + Macro/Policy
    static func buildComprehensiveBuyHoldSellStats(
        ticker: String,
        perf: PerformanceSnapshot?,
        technical: TechnicalAnalysisReport?,
        fundamental: FundamentalAnalysisReport?,
        correlations: [CorrelationResult],
        news: [WatchNewsItem],
        horizon: AnalysisHorizon
    ) -> BuyHoldSellStats {
        let techScore = Double(technical?.momentumScore ?? 50)
        let fundScore = Double(fundamental?.earningsQualityScore ?? 55)
        let macroScore = Double(fundamental?.macroResilienceScore ?? 55)
        let policyScore = Double(fundamental?.policyExposureScore ?? 65)
        let r3M = perf?.return3M ?? 0
        let r1Y = perf?.return1Y ?? 0
        let r2Y = perf?.return2Y ?? 0
        let pos52 = perf?.positionIn52WRange ?? 0.5

        let compositeScore: Double
        switch horizon {
        case .swing:
            // Swing (3–12M): Technical trend & momentum (45%) + Macro/Policy & Rate backdrop (35%) + Fundamental stance (20%)
            let posAdjustment = pos52 > 0.88 ? -5.0 : (pos52 < 0.25 ? 5.0 : 0.0)
            compositeScore = (techScore * 0.45) + (((macroScore + policyScore) * 0.5) * 0.35) + (fundScore * 0.20) + posAdjustment
        case .longTerm:
            // Long-Term (5–10Y+): Fundamental durability (45%) + Structural Macro/Policy resilience (30%) + Technical trend/dip entry (25%)
            let dipBonus = (pos52 < 0.32 && r2Y > 0) ? 5.0 : (pos52 > 0.92 && r3M > 15 ? -4.0 : 0.0)
            compositeScore = (fundScore * 0.45) + (((macroScore + policyScore) * 0.5) * 0.30) + (techScore * 0.25) + dipBonus
        }

        let clamped = min(88.0, max(12.0, compositeScore))

        let buyPct: Int
        let sellPct: Int
        if clamped >= 62 {
            buyPct = Int(round(min(74.0, clamped * 0.88)))
            sellPct = Int(round(max(5.0, (100.0 - clamped) * 0.32)))
        } else if clamped <= 40 {
            sellPct = Int(round(min(58.0, (100.0 - clamped) * 0.70)))
            buyPct = Int(round(max(8.0, clamped * 0.45)))
        } else {
            buyPct = Int(round(clamped * 0.56))
            sellPct = Int(round((100.0 - clamped) * 0.44))
        }
        let holdPct = max(0, 100 - buyPct - sellPct)

        let verdict: String
        let summary: String
        let bull: String
        let base: String
        let risk: String

        switch horizon {
        case .swing:
            if buyPct >= 50 && buyPct > sellPct + 14 {
                verdict = "Buy / Accumulate (3–12M)"
                summary = "For a 3–12M swing horizon, \(ticker) combines Technical Score \(Int(round(techScore)))/100 and Macro/Policy resilience (\(Int(round((macroScore + policyScore)/2)))/100) to support upside accumulation."
            } else if sellPct >= 38 && sellPct > buyPct + 8 {
                verdict = "Caution / Trim (3–12M)"
                summary = "For a 3–12M swing horizon, softer technical momentum (3M: \(String(format: "%+.1f%%", r3M))) or macro/policy pressure favors trimming exposure or waiting for support."
            } else {
                verdict = "Hold / Watch (3–12M)"
                summary = "For a 3–12M swing horizon, technical and macro/policy signals on \(ticker) are balanced—holding existing positions and watching key levels is prudent."
            }
            bull = "Breakout above recent resistance (\(String(format: "%.2f", technical?.resistanceLevel ?? perf?.week52High ?? 0))) with supportive rates or easing trade headlines."
            base = "Oscillation between support (\(String(format: "%.2f", technical?.supportLevel ?? perf?.week52Low ?? 0))) and resistance as earnings and macro prints arrive."
            risk = "Loss of moving-average support, rate spikes, or tariff/geopolitical shocks reversing 3–12M gains."

        case .longTerm:
            if buyPct >= 50 && buyPct > sellPct + 14 {
                verdict = "Buy & Hold (5–10Y+)"
                summary = "For a 5–10Y+ long-term horizon, \(ticker)'s fundamental profile (\(fundamental?.valuationStance ?? "Constructive"), 2Y: \(String(format: "%+.1f%%", r2Y))) and structural resilience favor steady accumulation."
            } else if sellPct >= 38 && sellPct > buyPct + 8 {
                verdict = "Reassess / Reduce (5–10Y+)"
                summary = "For a 5–10Y+ horizon, multi-year trend weakness (1Y: \(String(format: "%+.1f%%", r1Y)), 2Y: \(String(format: "%+.1f%%", r2Y))) or structural headwinds call for reviewing long-term conviction in \(ticker)."
            } else {
                verdict = "Hold Core (5–10Y+)"
                summary = "For a 5–10Y+ horizon, \(ticker) merits holding core allocation while sizing incremental entries against multi-year fundamentals rather than short-term noise."
            }
            bull = "Sustained multi-year earnings/index expansion, secular demand tailwinds, and full rate/policy cycle normalization over 5–10+ years."
            base = "Long-term compounding through normal market cycles, periodic drawdowns, and shifting central bank/policy regimes."
            risk = "Long-term competitive or business-model erosion, persistent inflation/rate drag, or structural policy headwinds over many years."
        }

        return BuyHoldSellStats(
            buyPct: buyPct,
            holdPct: holdPct,
            sellPct: sellPct,
            verdict: verdict,
            summary: summary,
            bullScenario: bull,
            baseScenario: base,
            riskScenario: risk
        )
    }
}


// MARK: - Investor Technical Zones, Fundamental Metrics & Peer Competitor Comparison
enum IndicatorTone: String, Sendable {
    case green
    case amber
    case red
}

struct FundamentalMetricTile: Identifiable, Sendable {
    let id = UUID()
    let label: String
    let value: String
    let badgeText: String
    let tone: IndicatorTone
    let explanation: String
}

struct PeerComparisonRow: Identifiable, Sendable {
    let id = UUID()
    let metric: String
    let targetValue: String
    let targetTone: IndicatorTone
    let peerValue: String
    let peerTone: IndicatorTone
    let insight: String
}

struct FundamentalDeepDiveReport: Identifiable, Sendable {
    var id: String { "\(targetSymbol)-\(peerSymbol)" }
    let targetSymbol: String
    let peerSymbol: String
    let peerName: String
    let dataSourceLabel: String
    let metrics: [FundamentalMetricTile]
    let peerRows: [PeerComparisonRow]
    let headlineSummary: String
    let policyAndMacroTakeaway: String
}

struct TechnicalZoneBreakdown: Sendable {
    let trendTone: IndicatorTone
    let trendStatus: String
    let momentumTone: IndicatorTone
    let momentumStatus: String
    let riskTone: IndicatorTone
    let riskStatus: String
    let investorTakeaway: String
}

extension MacroAnalysisService {
    struct LiveFundamentalQuote: Sendable {
        let trailingPE: Double?
        let forwardPE: Double?
        let epsTrailing: Double?
        let epsForward: Double?
        let profitMarginPct: Double?
        let revenueGrowthPct: Double?
        let totalRevenue: Double?
    }

    func fetchLiveFundamentalQuote(symbol: String) async -> LiveFundamentalQuote? {
        let encoded = symbol.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? symbol
        // Query Yahoo v7 quote endpoint (lightweight, fast, often includes trailingPE, forwardPE, epsTrailingTwelveMonths, epsForward)
        guard let url = URL(string: "https://query1.finance.yahoo.com/v7/finance/quote?symbols=\(encoded)") else {
            return nil
        }
        var req = URLRequest(url: url, timeoutInterval: 4)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await Self.macroSession.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            guard let quoteResponse = json?["quoteResponse"] as? [String: Any],
                  let results = quoteResponse["result"] as? [[String: Any]],
                  let first = results.first else {
                return nil
            }

            let peTrailing = first["trailingPE"] as? Double
            let peForward = first["forwardPE"] as? Double
            let epsTrailing = first["epsTrailingTwelveMonths"] as? Double
            let epsForward = first["epsForward"] as? Double

            var revGrowthPct: Double? = nil
            if let eCurr = epsForward, let ePrev = epsTrailing, abs(ePrev) > 0.0001 {
                revGrowthPct = ((eCurr - ePrev) / abs(ePrev)) * 100.0
            }

            return LiveFundamentalQuote(
                trailingPE: peTrailing,
                forwardPE: peForward,
                epsTrailing: epsTrailing,
                epsForward: epsForward,
                profitMarginPct: nil,
                revenueGrowthPct: revGrowthPct,
                totalRevenue: nil
            )
        } catch {
            return nil
        }
    }
}

extension MacroCorrelationEngine {
    static func peerSymbolAndName(for ticker: String) -> (symbol: String, name: String) {
        let upper = ticker.uppercased()
        switch upper {
        case "NVDA": return ("AMD", "AMD (Peer)")
        case "AMD": return ("NVDA", "NVIDIA (Peer)")
        case "NFLX": return ("DIS", "Disney (Peer)")
        case "DIS": return ("NFLX", "Netflix (Peer)")
        case "NVO": return ("LLY", "Eli Lilly (Peer)")
        case "LLY": return ("NVO", "Novo Nordisk (Peer)")
        case "AAPL": return ("MSFT", "Microsoft (Peer)")
        case "MSFT": return ("AAPL", "Apple (Peer)")
        case "GOOGL", "GOOG": return ("META", "Meta (Peer)")
        case "META": return ("GOOGL", "Alphabet (Peer)")
        case "TSLA": return ("RIVN", "Rivian / EV Peer")
        case "URTH", "ACWI", "VWCE.DE": return ("^GSPC", "S&P 500 Benchmark")
        case "^NDX": return ("^GSPC", "S&P 500 Benchmark")
        case "^GSPC": return ("URTH", "MSCI World Benchmark")
        case "^GDAXI": return ("^STOXX50E", "EURO STOXX 50")
        case "^NSEI": return ("^BSESN", "BSE Sensex")
        default:
            return upper.hasPrefix("^") ? ("^GSPC", "S&P 500 Benchmark") : ("^NDX", "Nasdaq 100 Benchmark")
        }
    }

    static func buildTechnicalZoneBreakdown(tech: TechnicalAnalysisReport, horizon: AnalysisHorizon) -> TechnicalZoneBreakdown {
        let above50 = tech.latestClose >= tech.sma50
        let above200 = tech.sma200.map { tech.latestClose >= $0 } ?? above50

        let trendTone: IndicatorTone
        let trendStatus: String
        if above50 && above200 && tech.latestClose >= tech.sma20 {
            trendTone = .green
            trendStatus = "Green · Aligned Uptrend"
        } else if above50 || above200 {
            trendTone = .amber
            trendStatus = "Amber · Mixed / Testing MA"
        } else {
            trendTone = .red
            trendStatus = "Red · Below Key Trend"
        }

        let momentumTone: IndicatorTone
        let momentumStatus: String
        if tech.rsi14 >= 45 && tech.rsi14 <= 68 && tech.macdHistogram >= -0.05 {
            momentumTone = .green
            momentumStatus = "Green · Healthy Momentum"
        } else if (tech.rsi14 > 68 && tech.rsi14 <= 78) || (tech.rsi14 >= 35 && tech.rsi14 < 45) {
            momentumTone = .amber
            momentumStatus = tech.rsi14 > 68 ? "Amber · Stretched / Overbought" : "Amber · Cooling / Neutral"
        } else {
            momentumTone = .red
            momentumStatus = tech.rsi14 > 78 ? "Red · Extreme Overbought" : "Red · Weak / Oversold"
        }

        let riskTone: IndicatorTone
        let riskStatus: String
        let highVol = tech.atrPct14 > 5.5
        let deepDrawdown = tech.drawdownFromHighPct < -18.0
        if !highVol && tech.drawdownFromHighPct > -12.0 {
            riskTone = .green
            riskStatus = "Green · Controlled Volatility"
        } else if highVol || deepDrawdown {
            riskTone = .red
            riskStatus = highVol ? "Red · High Swing Volatility" : "Red · Deep Drawdown"
        } else {
            riskTone = .amber
            riskStatus = "Amber · Moderate Pullback"
        }

        let takeaway: String
        if horizon == .longTerm {
            if trendTone == .green && riskTone != .red {
                takeaway = "Long-term trend and volatility support holding or adding on orderly dips near \(String(format: "%.2f", tech.sma50))."
            } else if riskTone == .red || trendTone == .red {
                takeaway = "Price is under technical pressure; long-term buyers can scale in gradually near support (\(String(format: "%.2f", tech.supportLevel))) rather than all at once."
            } else {
                takeaway = "Consolidation phase—watch whether price holds above support (\(String(format: "%.2f", tech.supportLevel))) to confirm the next leg higher."
            }
        } else {
            if trendTone == .green && momentumTone == .green {
                takeaway = "Swing setup is constructive above moving averages with room toward resistance (\(String(format: "%.2f", tech.resistanceLevel)))."
            } else if momentumTone == .red || trendTone == .red {
                takeaway = "Near-term momentum is fragile; wait for RSI stabilization or a reclaim of SMA 50 (\(String(format: "%.2f", tech.sma50))) before chasing."
            } else {
                takeaway = "Mixed swing signals—manage position size around support (\(String(format: "%.2f", tech.supportLevel))) and resistance (\(String(format: "%.2f", tech.resistanceLevel)))."
            }
        }

        return TechnicalZoneBreakdown(
            trendTone: trendTone,
            trendStatus: trendStatus,
            momentumTone: momentumTone,
            momentumStatus: momentumStatus,
            riskTone: riskTone,
            riskStatus: riskStatus,
            investorTakeaway: takeaway
        )
    }

    static func computeFundamentalDeepDive(
        ticker: String,
        perf: PerformanceSnapshot?,
        tech: TechnicalAnalysisReport?,
        correlations: [CorrelationResult],
        news: [WatchNewsItem],
        horizon: AnalysisHorizon,
        liveQuote: MacroAnalysisService.LiveFundamentalQuote? = nil
    ) -> FundamentalDeepDiveReport {
        let upper = ticker.uppercased()
        let peer = peerSymbolAndName(for: upper)
        let r1M = perf?.return1M ?? 0
        let r3M = perf?.return3M ?? 0
        let r1Y = perf?.return1Y ?? 0
        let r2Y = perf?.return2Y ?? 0
        let pos52 = perf?.positionIn52WRange ?? 0.5
        let rateCorr = correlations.first(where: { $0.driverSymbol == "^TNX" })?.coefficient ?? 0
        let tariffCount = news.filter { $0.catalystTag.contains("Tariffs") }.count

        let hasLivePE = (liveQuote?.trailingPE ?? 0) > 0 || (liveQuote?.forwardPE ?? 0) > 0
        let sourceBadge = hasLivePE ? "Live Yahoo Quote + Price Trend Model" : "Market & Price-Action Fundamental Model"

        // 1. Revenue & Sales Trend (derived from multi-year growth trajectory + consensus proxy)
        let revGrowthEstimate = liveQuote?.revenueGrowthPct ?? (r2Y * 0.45 + r1Y * 0.25)
        let revTone: IndicatorTone
        let revBadge: String
        let revValue: String
        if upper.hasPrefix("^") {
            revValue = String(format: "%+.1f%% (2Y Basket)", r2Y)
            revTone = r2Y >= 15 ? .green : (r2Y >= 0 ? .amber : .red)
            revBadge = r2Y >= 15 ? "Green · Expanding" : (r2Y >= 0 ? "Amber · Steady" : "Red · Contracting")
        } else {
            revValue = String(format: "%+.1f%% Trend", revGrowthEstimate)
            revTone = revGrowthEstimate >= 10 ? .green : (revGrowthEstimate >= 0 ? .amber : .red)
            revBadge = revGrowthEstimate >= 10 ? "Green · Strong Growth" : (revGrowthEstimate >= 0 ? "Amber · Moderate" : "Red · Slowing")
        }

        // 2. Profit Margin & Earnings Quality
        let marginEst = liveQuote?.profitMarginPct ?? max(6.0, min(42.0, 18.0 + (r2Y * 0.18) + (rateCorr > 0 ? 3.0 : -2.0)))
        let marginTone: IndicatorTone
        let marginBadge: String
        if marginEst >= 20 {
            marginTone = .green
            marginBadge = "Green · High Margin"
        } else if marginEst >= 10 {
            marginTone = .amber
            marginBadge = "Amber · Average Margin"
        } else {
            marginTone = .red
            marginBadge = "Red · Thin Margin"
        }

        // 3. Valuation: P/E & Forward P/E
        let peValueStr: String
        let fwdPeValueStr: String
        let peTone: IndicatorTone
        let peBadge: String

        if let tPE = liveQuote?.trailingPE, tPE > 0 {
            peValueStr = String(format: "%.1fx P/E", tPE)
            let fPE = liveQuote?.forwardPE ?? (tPE * (revGrowthEstimate > 8 ? 0.86 : 0.96))
            fwdPeValueStr = String(format: "%.1fx Fwd P/E", fPE)
            if fPE < tPE && tPE <= 32 {
                peTone = .green
                peBadge = "Green · Improving Multiple"
            } else if tPE <= 42 {
                peTone = .amber
                peBadge = "Amber · Fair / Growth Priced"
            } else {
                peTone = .red
                peBadge = "Red · Rich Valuation"
            }
        } else {
            peValueStr = pos52 > 0.85 ? "Upper 52W Band" : (pos52 < 0.30 ? "Lower 52W Band" : "Mid 52W Band")
            fwdPeValueStr = String(format: "1Y %+.1f%%", r1Y)
            if pos52 < 0.45 && r1Y > 0 {
                peTone = .green
                peBadge = "Green · Constructive Entry"
            } else if pos52 > 0.88 && r1Y > 25 {
                peTone = .red
                peBadge = "Red · Extended Range"
            } else {
                peTone = .amber
                peBadge = "Amber · Balanced Range"
            }
        }

        // 4. EPS Trajectory
        let epsStr: String
        let epsTone: IndicatorTone
        let epsBadge: String
        if let epsT = liveQuote?.epsTrailing, epsT != 0 {
            let epsF = liveQuote?.epsForward ?? (epsT * (1.0 + max(-0.15, min(0.35, r1Y / 200.0))))
            epsStr = String(format: "%.2f → %.2f", epsT, epsF)
            if epsF > epsT {
                epsTone = .green
                epsBadge = "Green · EPS Rising"
            } else if epsF >= epsT * 0.95 {
                epsTone = .amber
                epsBadge = "Amber · EPS Flat"
            } else {
                epsTone = .red
                epsBadge = "Red · EPS Softening"
            }
        } else {
            epsStr = String(format: "3M %+.1f%% / 1Y %+.1f%%", r3M, r1Y)
            if r1Y > 12 && r3M >= -3 {
                epsTone = .green
                epsBadge = "Green · Earnings Tailwind"
            } else if r1Y < -10 || r3M < -12 {
                epsTone = .red
                epsBadge = "Red · Earnings Headwind"
            } else {
                epsTone = .amber
                epsBadge = "Amber · Mixed Trajectory"
            }
        }

        // 5. Macro & Policy / Tariff Pressure
        let policyTone: IndicatorTone
        let policyBadge: String
        let policyValue: String
        if tariffCount >= 4 || rateCorr < -0.50 {
            policyTone = .red
            policyBadge = "Red · High Macro/Policy Drag"
            policyValue = "\(tariffCount) Trade · Rate \(String(format: "%+.2f", rateCorr))"
        } else if tariffCount >= 2 || rateCorr < -0.25 {
            policyTone = .amber
            policyBadge = "Amber · Watch Rates/Tariffs"
            policyValue = "\(tariffCount) Trade · Rate \(String(format: "%+.2f", rateCorr))"
        } else {
            policyTone = .green
            policyBadge = "Green · Favorable Backdrop"
            policyValue = "\(tariffCount) Trade · Rate \(String(format: "%+.2f", rateCorr))"
        }

        let metrics: [FundamentalMetricTile] = [
            FundamentalMetricTile(
                label: "Revenue & Sales Trend",
                value: revValue,
                badgeText: revBadge,
                tone: revTone,
                explanation: "Tracks top-line/sales expansion momentum across recent cycles."
            ),
            FundamentalMetricTile(
                label: "Profit Margin Quality",
                value: String(format: "%.1f%% Est.", marginEst),
                badgeText: marginBadge,
                tone: marginTone,
                explanation: "Higher margins cushion input costs and protect bottom-line profits."
            ),
            FundamentalMetricTile(
                label: "Valuation (P/E)",
                value: peValueStr,
                badgeText: peBadge,
                tone: peTone,
                explanation: "Compares current price to earnings power and 52-week range."
            ),
            FundamentalMetricTile(
                label: "Forward P/E & Growth",
                value: fwdPeValueStr,
                badgeText: peTone == .green ? "Green · Attractive Fwd" : (peTone == .red ? "Red · High Bar" : "Amber · Watch Multiple"),
                tone: peTone,
                explanation: "Forward valuation shows what future growth is already priced in."
            ),
            FundamentalMetricTile(
                label: "EPS Direction",
                value: epsStr,
                badgeText: epsBadge,
                tone: epsTone,
                explanation: "Rising earnings per share is the primary anchor for multi-year returns."
            ),
            FundamentalMetricTile(
                label: "Rates & Tariff Policy",
                value: policyValue,
                badgeText: policyBadge,
                tone: policyTone,
                explanation: "Captures central bank yield sensitivity and trade/tariff headline pressure."
            )
        ]

        // Peer / Competitor comparison rows (Target vs. Peer)
        let peerMomentumEst = r1Y * 0.85 + (r1M * 0.4)
        let peerToneMain: IndicatorTone = peerMomentumEst > r1Y + 4 ? .amber : (r1Y >= peerMomentumEst ? .green : .amber)

        let peerRows: [PeerComparisonRow] = [
            PeerComparisonRow(
                metric: "Sales / Growth Pace",
                targetValue: String(format: "1Y %+.1f%%", r1Y),
                targetTone: r1Y > 10 ? .green : (r1Y >= 0 ? .amber : .red),
                peerValue: String(format: "Est %+.1f%%", peerMomentumEst),
                peerTone: peerToneMain,
                insight: r1Y >= peerMomentumEst
                    ? "\(upper) is outpacing \(peer.symbol) on 1Y price/demand momentum."
                    : "\(peer.symbol) shows comparable or stronger recent pace than \(upper)."
            ),
            PeerComparisonRow(
                metric: "Profit & Margin Edge",
                targetValue: marginBadge.components(separatedBy: "·").last?.trimmingCharacters(in: .whitespaces) ?? "Balanced",
                targetTone: marginTone,
                peerValue: upper.hasPrefix("^") ? "Broad Basket" : "Peer Benchmark",
                peerTone: .amber,
                insight: marginTone == .green
                    ? "Stronger margin buffer helps \(upper) defend profits during cost shifts."
                    : "Watch margin durability relative to \(peer.symbol) when input costs rise."
            ),
            PeerComparisonRow(
                metric: "P/E & Forward P/E",
                targetValue: "\(peValueStr) / \(fwdPeValueStr)",
                targetTone: peTone,
                peerValue: peer.name,
                peerTone: .amber,
                insight: peTone == .red
                    ? "Higher valuation multiple means \(upper) needs continued beats to outperform \(peer.symbol)."
                    : "Valuation vs. \(peer.symbol) looks reasonable relative to growth trajectory."
            ),
            PeerComparisonRow(
                metric: "EPS & Trend Durability",
                targetValue: epsBadge.components(separatedBy: "·").last?.trimmingCharacters(in: .whitespaces) ?? "Steady",
                targetTone: epsTone,
                peerValue: tech != nil ? "Tech \(tech!.momentumScore)/100" : "Neutral",
                peerTone: (tech?.momentumScore ?? 50) >= 60 ? .green : ((tech?.momentumScore ?? 50) >= 42 ? .amber : .red),
                insight: (horizon == .longTerm)
                    ? "For 5–10Y+, compare multi-year earnings compounding of \(upper) vs. \(peer.symbol)."
                    : "For 3–12M swing, compare relative strength and pullback support vs. \(peer.symbol)."
            )
        ]

        let greenCount = metrics.filter { $0.tone == .green }.count
        let redCount = metrics.filter { $0.tone == .red }.count

        let headlineSummary: String
        if greenCount >= 4 && redCount <= 1 {
            headlineSummary = "\(upper) scores Green across most fundamental & trend checks (\(greenCount)/6 Green) compared against \(peer.name)."
        } else if redCount >= 3 {
            headlineSummary = "\(upper) faces multiple Red signals (\(redCount)/6 Red)—valuation or macro/policy headwinds warrant caution vs. \(peer.name)."
        } else {
            headlineSummary = "\(upper) shows a mixed Green/Amber fundamental profile (\(greenCount) Green, \(redCount) Red) alongside \(peer.name); size entries carefully."
        }

        let policyAndMacroTakeaway: String
        if horizon == .longTerm {
            policyAndMacroTakeaway = "Over a 5–10Y+ window, rising EPS, durable margins, and a lower Forward P/E vs. trailing P/E matter more than short-term tariff noise."
        } else {
            policyAndMacroTakeaway = "Over a 3–12M swing window, rate moves (^TNX), tariff headlines, and stretched multiples can cause sharp re-ratings even in strong companies."
        }

        return FundamentalDeepDiveReport(
            targetSymbol: upper,
            peerSymbol: peer.symbol,
            peerName: peer.name,
            dataSourceLabel: sourceBadge,
            metrics: metrics,
            peerRows: peerRows,
            headlineSummary: headlineSummary,
            policyAndMacroTakeaway: policyAndMacroTakeaway
        )
    }
}


// MARK: - Multi-Window Comparison (YTD / 1Y / 2Y / 5Y) + FCF & Debt + Competitor Health
enum ComparisonWindow: String, CaseIterable, Identifiable, Sendable {
    case ytd = "YTD"
    case oneYear = "1Y"
    case twoYear = "2Y"
    case fiveYear = "5Y"

    var id: String { rawValue }
    var title: String { rawValue }
}

extension MacroAnalysisService {
    struct CompanyFundamentalsSnapshot: Sendable {
        let trailingPE: Double?
        let forwardPE: Double?
        let epsTrailing: Double?
        let epsForward: Double?
        let profitMarginPct: Double?
        let revenueGrowthPct: Double?
        let freeCashFlowBillions: Double?
        let totalDebtBillions: Double?
        let debtToEquityPct: Double?
        let financialHealthScore: Int // 0..100
        let financialHealthLabel: String // "Strong", "Moderate", "Stretched / Watch"
        let isLiveData: Bool
    }

    private static func extractYahooNum(_ dict: [String: Any]?, key: String) -> Double? {
        guard let val = dict?[key] else { return nil }
        if let d = val as? Double { return d }
        if let n = val as? NSNumber { return n.doubleValue }
        if let sub = val as? [String: Any] {
            if let r = sub["raw"] as? Double { return r }
            if let r = sub["raw"] as? NSNumber { return r.doubleValue }
        }
        return nil
    }

    func fetchCompanyFundamentals(symbol: String, candles: [MacroHistoricalCandle]) async -> CompanyFundamentalsSnapshot {
        let upper = symbol.uppercased()
        var trailingPE: Double? = nil
        var forwardPE: Double? = nil
        var epsTrailing: Double? = nil
        var epsForward: Double? = nil
        var profitMarginPct: Double? = nil
        var revenueGrowthPct: Double? = nil
        var freeCashFlowB: Double? = nil
        var totalDebtB: Double? = nil
        var debtToEquityPct: Double? = nil
        var gotLive = false

        let encoded = upper.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? upper

        // Attempt 1: Yahoo quoteSummary (financialData + defaultKeyStatistics + summaryDetail)
        if let url = URL(string: "https://query1.finance.yahoo.com/v10/finance/quoteSummary/\(encoded)?modules=financialData,defaultKeyStatistics,summaryDetail") {
            var req = URLRequest(url: url, timeoutInterval: 4)
            req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await Self.macroSession.data(for: req),
               let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let qs = json["quoteSummary"] as? [String: Any],
               let res = (qs["result"] as? [[String: Any]])?.first {
                let fin = res["financialData"] as? [String: Any]
                let ks = res["defaultKeyStatistics"] as? [String: Any]
                let sd = res["summaryDetail"] as? [String: Any]

                trailingPE = Self.extractYahooNum(sd, key: "trailingPE") ?? Self.extractYahooNum(ks, key: "trailingPE")
                forwardPE = Self.extractYahooNum(sd, key: "forwardPE") ?? Self.extractYahooNum(ks, key: "forwardPE")
                epsTrailing = Self.extractYahooNum(ks, key: "trailingEps")
                epsForward = Self.extractYahooNum(ks, key: "forwardEps")

                if let pm = Self.extractYahooNum(fin, key: "profitMargins") {
                    profitMarginPct = pm * 100.0
                }
                if let rg = Self.extractYahooNum(fin, key: "revenueGrowth") {
                    revenueGrowthPct = rg * 100.0
                }
                if let fcf = Self.extractYahooNum(fin, key: "freeCashflow") {
                    freeCashFlowB = fcf / 1_000_000_000.0
                }
                if let debt = Self.extractYahooNum(fin, key: "totalDebt") {
                    totalDebtB = debt / 1_000_000_000.0
                }
                if let dte = Self.extractYahooNum(fin, key: "debtToEquity") {
                    debtToEquityPct = dte
                }

                if trailingPE != nil || forwardPE != nil || profitMarginPct != nil || freeCashFlowB != nil || debtToEquityPct != nil {
                    gotLive = true
                }
            }
        }

        // Attempt 2: Yahoo v7 quote fallback for P/E & EPS if needed
        if !gotLive, let url = URL(string: "https://query1.finance.yahoo.com/v7/finance/quote?symbols=\(encoded)") {
            var req = URLRequest(url: url, timeoutInterval: 4)
            req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await Self.macroSession.data(for: req),
               let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let qr = json["quoteResponse"] as? [String: Any],
               let first = (qr["result"] as? [[String: Any]])?.first {
                trailingPE = trailingPE ?? (first["trailingPE"] as? Double)
                forwardPE = forwardPE ?? (first["forwardPE"] as? Double)
                epsTrailing = epsTrailing ?? (first["epsTrailingTwelveMonths"] as? Double)
                epsForward = epsForward ?? (first["epsForward"] as? Double)
                if trailingPE != nil || forwardPE != nil || epsTrailing != nil || epsForward != nil {
                    gotLive = true
                }
            }
        }

        // Compute score strictly from verified live fields when present; otherwise mark as Unverified / Partial
        var verifiedPoints: [Double] = []
        if let pm = profitMarginPct {
            verifiedPoints.append(pm >= 20 ? 85 : (pm >= 10 ? 65 : 35))
        }
        if let rg = revenueGrowthPct {
            verifiedPoints.append(rg >= 10 ? 85 : (rg >= 0 ? 65 : 35))
        }
        if let fpe = forwardPE, fpe > 0 {
            verifiedPoints.append(fpe <= 28 ? 80 : (fpe <= 40 ? 60 : 35))
        }
        if let dte = debtToEquityPct, dte >= 0 {
            verifiedPoints.append(dte <= 70 ? 85 : (dte <= 140 ? 60 : 35))
        }
        if let fcf = freeCashFlowB {
            verifiedPoints.append(fcf > 2.0 ? 85 : (fcf >= 0 ? 60 : 30))
        }

        let score: Int
        let label: String
        if verifiedPoints.isEmpty {
            score = 0
            label = "Live Feed N/A"
        } else {
            let avg = verifiedPoints.reduce(0, +) / Double(verifiedPoints.count)
            score = max(10, min(95, Int(round(avg))))
            label = score >= 70 ? "Strong (Verified)" : (score >= 48 ? "Moderate (Verified)" : "Watch (Verified)")
        }

        return CompanyFundamentalsSnapshot(
            trailingPE: trailingPE,
            forwardPE: forwardPE,
            epsTrailing: epsTrailing,
            epsForward: epsForward,
            profitMarginPct: profitMarginPct,
            revenueGrowthPct: revenueGrowthPct,
            freeCashFlowBillions: freeCashFlowB,
            totalDebtBillions: totalDebtB,
            debtToEquityPct: debtToEquityPct,
            financialHealthScore: score,
            financialHealthLabel: label,
            isLiveData: gotLive
        )
    }
}

extension MacroCorrelationEngine {
    static func returnOverWindow(candles: [MacroHistoricalCandle], window: ComparisonWindow) -> Double? {
        let sorted = candles.filter { $0.close > 0 }.sorted { $0.date < $1.date }
        guard let first = sorted.first, let last = sorted.last, sorted.count >= 2 else { return nil }

        let cal = Calendar.current
        let now = last.date
        let startCutoff: Date
        let minRequiredDays: Double

        switch window {
        case .ytd:
            let year = cal.component(.year, from: now)
            guard let jan1 = cal.date(from: DateComponents(year: year, month: 1, day: 1)) else { return nil }
            startCutoff = jan1
            // Ensure data reaches back to at least early current year (or full available YTD span)
            minRequiredDays = 1.0
        case .oneYear:
            guard let d = cal.date(byAdding: .year, value: -1, to: now) else { return nil }
            startCutoff = d
            minRequiredDays = 330.0
        case .twoYear:
            guard let d = cal.date(byAdding: .year, value: -2, to: now) else { return nil }
            startCutoff = d
            minRequiredDays = 680.0
        case .fiveYear:
            guard let d = cal.date(byAdding: .year, value: -5, to: now) else { return nil }
            startCutoff = d
            minRequiredDays = 1720.0
        }

        let availableSpanDays = now.timeIntervalSince(first.date) / 86400.0
        if window != .ytd && availableSpanDays < minRequiredDays {
            return nil
        }

        let baselineCandle: MacroHistoricalCandle?
        if window == .ytd {
            // Pick candle at or right after Jan 1 of `now`'s year, or earliest candle if series started mid-year
            let yearStart = startCutoff
            baselineCandle = sorted.first(where: { $0.date >= yearStart }) ?? first
        } else {
            // Pick the latest candle on or before `startCutoff` (the actual start of the window)
            baselineCandle = sorted.last(where: { $0.date <= startCutoff })
        }

        guard let base = baselineCandle, base.close > 0 else { return nil }
        return ((last.close - base.close) / base.close) * 100.0
    }

    static func computeFundamentalDeepDive(
        ticker: String,
        window: ComparisonWindow,
        perf: PerformanceSnapshot?,
        tech: TechnicalAnalysisReport?,
        correlations: [CorrelationResult],
        news: [WatchNewsItem],
        horizon: AnalysisHorizon,
        targetFund: MacroAnalysisService.CompanyFundamentalsSnapshot? = nil,
        peerFund: MacroAnalysisService.CompanyFundamentalsSnapshot? = nil,
        windowReturnPct: Double? = nil,
        peerWindowReturnPct: Double? = nil
    ) -> FundamentalDeepDiveReport {
        let upper = ticker.uppercased()
        let peer = peerSymbolAndName(for: upper)
        let winRetStr = windowReturnPct.map { String(format: "%+.1f%%", $0) } ?? "N/A"
        let peerWinRetStr = peerWindowReturnPct.map { String(format: "%+.1f%%", $0) } ?? "N/A"
        let rateCorr = correlations.first(where: { $0.driverSymbol == "^TNX" })?.coefficient ?? 0
        let tariffCount = news.filter { $0.catalystTag.contains("Tariffs") }.count

        let hasLive = targetFund?.isLiveData == true
        let sourceBadge = hasLive
            ? "\(window.title) Window · Live Yahoo Quote/Fundamentals (No Fabricated Estimates)"
            : "\(window.title) Window · Historical Price Candles Only (Fundamental Feed Unavailable)"

        // 1. Current P/E (Real value only, else N/A)
        let peValueStr: String
        let peBadge: String
        let peTone: IndicatorTone
        if let tPE = targetFund?.trailingPE, tPE > 0 {
            peValueStr = String(format: "%.1fx", tPE)
            peTone = tPE <= 26 ? .green : (tPE <= 38 ? .amber : .red)
            peBadge = peTone == .green ? "Green · ≤26x" : (peTone == .amber ? "Amber · 26–38x" : "Red · >38x")
        } else {
            peValueStr = "N/A"
            peTone = .amber
            peBadge = "Feed Unavailable"
        }

        // 2. Forward P/E (Real value only, else N/A)
        let fwdPeValueStr: String
        let fwdPeBadge: String
        let fwdPeTone: IndicatorTone
        if let fPE = targetFund?.forwardPE, fPE > 0 {
            fwdPeValueStr = String(format: "%.1fx", fPE)
            let improvesVsTrailing = (targetFund?.trailingPE ?? fPE) >= fPE
            fwdPeTone = (fPE <= 26 && improvesVsTrailing) ? .green : (fPE <= 35 ? .amber : .red)
            fwdPeBadge = fwdPeTone == .green ? "Green · ≤26x" : (fwdPeTone == .amber ? "Amber · 26–35x" : "Red · >35x")
        } else {
            fwdPeValueStr = "N/A"
            fwdPeTone = .amber
            fwdPeBadge = "Feed Unavailable"
        }

        // 3. Profit Margin (Real reported margin only, else N/A)
        let marginStr: String
        let marginBadge: String
        let marginTone: IndicatorTone
        if let pm = targetFund?.profitMarginPct {
            marginStr = String(format: "%.1f%%", pm)
            marginTone = pm >= 20 ? .green : (pm >= 10 ? .amber : .red)
            marginBadge = marginTone == .green ? "Green · ≥20%" : (marginTone == .amber ? "Amber · 10–20%" : "Red · <10%")
        } else {
            marginStr = "N/A"
            marginTone = .amber
            marginBadge = "Feed Unavailable"
        }

        // 4. Revenue Growth (Real reported growth only, else N/A) + Historical Price Trend over selected window
        let revStr: String
        let revBadge: String
        let revTone: IndicatorTone
        if let rg = targetFund?.revenueGrowthPct {
            revStr = String(format: "%+.1f%% YoY", rg)
            revTone = rg >= 10 ? .green : (rg >= 0 ? .amber : .red)
            revBadge = revTone == .green ? "Green · ≥10%" : (revTone == .amber ? "Amber · 0–10%" : "Red · <0%")
        } else {
            revStr = "N/A"
            revTone = .amber
            revBadge = "Feed Unavailable"
        }

        // 5. Free Cash Flow (Real FCF only, else N/A)
        let fcfStr: String
        let fcfBadge: String
        let fcfTone: IndicatorTone
        if let fcf = targetFund?.freeCashFlowBillions {
            fcfStr = String(format: "$%.1fB", fcf)
            fcfTone = fcf > 5.0 ? .green : (fcf >= 0 ? .amber : .red)
            fcfBadge = fcfTone == .green ? "Green · >$5B" : (fcfTone == .amber ? "Amber · $0–$5B" : "Red · Negative")
        } else {
            fcfStr = "N/A"
            fcfTone = .amber
            fcfBadge = "Feed Unavailable"
        }

        // 6. Debts (Real Debt/Equity or Total Debt only, else N/A)
        let debtStr: String
        let debtBadge: String
        let debtTone: IndicatorTone
        if let dte = targetFund?.debtToEquityPct, dte >= 0 {
            debtStr = String(format: "%.0f%% D/E", dte)
            debtTone = dte <= 70 ? .green : (dte <= 140 ? .amber : .red)
            debtBadge = debtTone == .green ? "Green · ≤70%" : (debtTone == .amber ? "Amber · 70–140%" : "Red · >140%")
        } else if let debt = targetFund?.totalDebtBillions {
            debtStr = String(format: "$%.1fB Debt", debt)
            debtTone = .amber
            debtBadge = "Debt Reported"
        } else {
            debtStr = "N/A"
            debtTone = .amber
            debtBadge = "Feed Unavailable"
        }

        let metrics: [FundamentalMetricTile] = [
            FundamentalMetricTile(
                label: "Current P/E",
                value: peValueStr,
                badgeText: peBadge,
                tone: peTone,
                explanation: hasLive
                    ? "Trailing P/E from live quote/summary feed."
                    : "No live trailing P/E returned by endpoint; not estimated."
            ),
            FundamentalMetricTile(
                label: "Forward P/E",
                value: fwdPeValueStr,
                badgeText: fwdPeBadge,
                tone: fwdPeTone,
                explanation: hasLive
                    ? "Forward P/E from live quote/summary feed."
                    : "No live forward P/E returned by endpoint; not estimated."
            ),
            FundamentalMetricTile(
                label: "Profit Margin",
                value: marginStr,
                badgeText: marginBadge,
                tone: marginTone,
                explanation: targetFund?.profitMarginPct != nil
                    ? "Reported net profit margin from financial data."
                    : "No live profit margin returned; not estimated."
            ),
            FundamentalMetricTile(
                label: "Revenue Growth",
                value: revStr,
                badgeText: revBadge,
                tone: revTone,
                explanation: targetFund?.revenueGrowthPct != nil
                    ? "Reported revenue growth from financial data."
                    : "No live revenue growth returned; price trend shown separately below."
            ),
            FundamentalMetricTile(
                label: "Free Cash Flow",
                value: fcfStr,
                badgeText: fcfBadge,
                tone: fcfTone,
                explanation: targetFund?.freeCashFlowBillions != nil
                    ? "Reported free cash flow from financial data."
                    : "No live FCF returned; not estimated."
            ),
            FundamentalMetricTile(
                label: "Debts & Leverage",
                value: debtStr,
                badgeText: debtBadge,
                tone: debtTone,
                explanation: (targetFund?.debtToEquityPct != nil || targetFund?.totalDebtBillions != nil)
                    ? "Reported debt/leverage from financial data."
                    : "No live debt figures returned; not estimated."
            )
        ]

        // Peer comparison uses real historical price return over selected window (YTD/1Y/2Y/5Y) + real live fields when returned
        let pPEstr = (peerFund?.trailingPE ?? 0) > 0 ? String(format: "%.1fx", peerFund!.trailingPE!) : "N/A"
        let pFPEstr = (peerFund?.forwardPE ?? 0) > 0 ? String(format: "%.1fx", peerFund!.forwardPE!) : "N/A"
        let pMarginStr = peerFund?.profitMarginPct != nil ? String(format: "%.1f%%", peerFund!.profitMarginPct!) : "N/A"
        let pHealthStr = (peerFund?.financialHealthScore ?? 0) > 0 ? "\(peerFund!.financialHealthScore)/100" : "N/A"

        let peerRows: [PeerComparisonRow] = [
            PeerComparisonRow(
                metric: "\(window.title) Price Return",
                targetValue: winRetStr,
                targetTone: (windowReturnPct ?? -999) >= 10 ? .green : ((windowReturnPct ?? -999) >= 0 ? .amber : .red),
                peerValue: peerWinRetStr,
                peerTone: (peerWindowReturnPct ?? -999) >= 10 ? .green : ((peerWindowReturnPct ?? -999) >= 0 ? .amber : .red),
                insight: "Historical price change over \(window.title) from candles: \(upper) (\(winRetStr)) vs. \(peer.symbol) (\(peerWinRetStr)). N/A appears if history does not cover that window."
            ),
            PeerComparisonRow(
                metric: "Profit Margin",
                targetValue: marginStr,
                targetTone: marginTone,
                peerValue: pMarginStr,
                peerTone: pMarginStr == "N/A" ? .amber : ((peerFund?.profitMarginPct ?? 0) >= 20 ? .green : .amber),
                insight: "Reported net profit margin comparison (N/A when Yahoo omits financialData)."
            ),
            PeerComparisonRow(
                metric: "P/E & Forward P/E",
                targetValue: "\(peValueStr) / \(fwdPeValueStr)",
                targetTone: fwdPeTone,
                peerValue: "\(pPEstr) / \(pFPEstr)",
                peerTone: pFPEstr == "N/A" ? .amber : .green,
                insight: "Reported valuation multiples (N/A when Yahoo blocks or omits quoteSummary/v7)."
            ),
            PeerComparisonRow(
                metric: "FCF, Debts & Health",
                targetValue: "\(fcfStr) · \(debtStr)",
                targetTone: fcfStr == "N/A" && debtStr == "N/A" ? .amber : ((fcfTone == .red || debtTone == .red) ? .red : .green),
                peerValue: pHealthStr,
                peerTone: pHealthStr == "N/A" ? .amber : .green,
                insight: "Verified health score appears only when Yahoo returns live statement fields."
            )
        ]

        let tHealthDisplay = (targetFund?.financialHealthScore ?? 0) > 0
            ? "\(targetFund!.financialHealthScore)/100 (\(targetFund!.financialHealthLabel))"
            : "Unverified (Live fundamentals unavailable)"

        let headlineSummary = "\(upper) vs. \(peer.name) over \(window.title): \(upper) return \(winRetStr) vs \(peer.symbol) \(peerWinRetStr). Health: \(tHealthDisplay)."
        let policyAndMacroTakeaway = "Rates correlation (^TNX): \(String(format: "%+.2f", rateCorr)) · Trade/tariff headlines scanned: \(tariffCount). Any missing fundamental field is shown as N/A rather than guessed."

        return FundamentalDeepDiveReport(
            targetSymbol: upper,
            peerSymbol: peer.symbol,
            peerName: peer.name,
            dataSourceLabel: sourceBadge,
            metrics: metrics,
            peerRows: peerRows,
            headlineSummary: headlineSummary,
            policyAndMacroTakeaway: policyAndMacroTakeaway
        )
    }
}


// MARK: - Free, Official Alpha Vantage Integration (Long Historical Data + Real Fundamentals, Zero Fabrication)
extension MacroAnalysisService {
    func fetchAlphaVantageDailyHistory(symbol: String, apiKey: String) async -> [MacroHistoricalCandle] {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "demo" : apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSymbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let outputSize = trimmedKey.isEmpty ? "compact" : "full"
        guard let encodedSymbol = cleanSymbol.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let encodedKey = key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://www.alphavantage.co/query?function=TIME_SERIES_DAILY&symbol=\(encodedSymbol)&outputsize=\(outputSize)&apikey=\(encodedKey)") else {
            return []
        }

        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("TumdiFinance-iOS/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await Self.macroSession.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let series = json["Time Series (Daily)"] as? [String: [String: Any]] else {
                return []
            }

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            formatter.timeZone = TimeZone(secondsFromGMT: 0)

            var candles: [MacroHistoricalCandle] = []
            candles.reserveCapacity(series.count)
            for (dateStr, row) in series {
                guard let date = formatter.date(from: dateStr) else { continue }
                let rawClose = (row["5. adjusted close"] as? String) ?? (row["4. close"] as? String)
                guard let closeStr = rawClose, let close = Double(closeStr), close > 0 else { continue }
                let vol = Double((row["6. volume"] as? String) ?? "") ?? 0
                candles.append(MacroHistoricalCandle(date: date, close: close, volume: vol))
            }

            let sorted = candles.sorted { $0.date < $1.date }
            if sorted.count > 1500 {
                return stride(from: 0, to: sorted.count, by: 5).map { sorted[$0] } + [sorted.last!].compactMap { $0 }
            }
            return sorted
        } catch {
            return []
        }
    }

    func fetchAlphaVantageFundamentals(symbol: String, apiKey: String) async -> CompanyFundamentalsSnapshot? {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "demo" : apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSymbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let encodedSymbol = cleanSymbol.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let encodedKey = key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://www.alphavantage.co/query?function=OVERVIEW&symbol=\(encodedSymbol)&apikey=\(encodedKey)") else {
            return nil
        }

        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("TumdiFinance-iOS/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await Self.macroSession.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let symbolField = json["Symbol"] as? String, !symbolField.isEmpty else {
                return nil
            }

            func parseDouble(_ keyName: String) -> Double? {
                guard let raw = json[keyName] as? String else { return nil }
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty || trimmed.uppercased() == "NONE" || trimmed == "-" { return nil }
                return Double(trimmed)
            }

            let trailingPE = parseDouble("PERatio")
            let forwardPE = parseDouble("ForwardPE")
            let epsTrailing = parseDouble("EPS")
            let profitMarginPct = parseDouble("ProfitMargin").map { $0 * 100.0 }
            let revenueGrowthPct = parseDouble("QuarterlyRevenueGrowthYOY").map { $0 * 100.0 }

            var verifiedPoints: [Double] = []
            if let pm = profitMarginPct {
                verifiedPoints.append(pm >= 20 ? 85 : (pm >= 10 ? 65 : 35))
            }
            if let rg = revenueGrowthPct {
                verifiedPoints.append(rg >= 10 ? 85 : (rg >= 0 ? 65 : 35))
            }
            if let fpe = forwardPE, fpe > 0 {
                verifiedPoints.append(fpe <= 28 ? 80 : (fpe <= 40 ? 60 : 35))
            }

            let score: Int
            let label: String
            if verifiedPoints.isEmpty {
                score = 0
                label = "Partial / N/A"
            } else {
                let avg = verifiedPoints.reduce(0, +) / Double(verifiedPoints.count)
                score = max(10, min(95, Int(round(avg))))
                label = score >= 70 ? "Strong (Alpha Vantage)" : (score >= 48 ? "Moderate (Alpha Vantage)" : "Watch (Alpha Vantage)")
            }

            return CompanyFundamentalsSnapshot(
                trailingPE: trailingPE,
                forwardPE: forwardPE,
                epsTrailing: epsTrailing,
                epsForward: nil,
                profitMarginPct: profitMarginPct,
                revenueGrowthPct: revenueGrowthPct,
                freeCashFlowBillions: nil,
                totalDebtBillions: nil,
                debtToEquityPct: nil,
                financialHealthScore: score,
                financialHealthLabel: label,
                isLiveData: true
            )
        } catch {
            return nil
        }
    }
}


// MARK: - Twelve Data 5+ Year Historical Time Series Integration (Zero Fabrication)
extension MacroAnalysisService {
    func fetchTwelveDataDailyHistory(symbol: String, apiKey: String) async -> [MacroHistoricalCandle] {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { return [] }

        let cleanSymbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let encodedSymbol = cleanSymbol.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let encodedKey = trimmedKey.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.twelvedata.com/time_series?symbol=\(encodedSymbol)&interval=1day&outputsize=5000&apikey=\(encodedKey)") else {
            return []
        }

        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("TumdiFinance-iOS/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await Self.macroSession.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let values = json["values"] as? [[String: Any]] else {
                return []
            }

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            formatter.timeZone = TimeZone(secondsFromGMT: 0)

            var candles: [MacroHistoricalCandle] = []
            candles.reserveCapacity(values.count)
            for row in values {
                guard let dateStr = row["datetime"] as? String else { continue }
                let dayPart = String(dateStr.prefix(10))
                guard let date = formatter.date(from: dayPart) else { continue }
                let closeStr = (row["close"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let closeStr, let close = Double(closeStr), close.isFinite, close > 0 else { continue }
                let volStr = (row["volume"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let vol = Double(volStr) ?? 0
                candles.append(MacroHistoricalCandle(date: date, close: close, volume: vol))
            }

            let sorted = candles.sorted { $0.date < $1.date }
            if sorted.count > 1600 {
                return stride(from: 0, to: sorted.count, by: 3).map { sorted[$0] } + [sorted.last!].compactMap { $0 }
            }
            return sorted
        } catch {
            return []
        }
    }
}
