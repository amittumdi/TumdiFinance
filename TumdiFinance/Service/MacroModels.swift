import Foundation

nonisolated struct MacroHistoricalCandle: Identifiable, Codable, Sendable {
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

nonisolated struct MacroTimelineEvent: Identifiable, Codable, Sendable {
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

nonisolated struct WatchNewsItem: Identifiable, Codable, Sendable {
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

// MARK: - Plain-English Stock/Index Outlook & Trend Signal Distribution Models
struct PerformanceSnapshot: Sendable {
    let return1M: Double
    let return3M: Double
    let return1Y: Double
    let return2Y: Double?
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
    let verdict: String // "Uptrend", "Neutral", "Caution / Sell"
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

// MARK: - Multi-Window Comparison (YTD / 1Y / 2Y / 5Y) + FCF & Debt + Competitor Health
enum ComparisonWindow: String, CaseIterable, Identifiable, Sendable {
    case ytd = "YTD"
    case oneYear = "1Y"
    case twoYear = "2Y"
    case fiveYear = "5Y"

    var id: String { rawValue }
    var title: String { rawValue }
}
