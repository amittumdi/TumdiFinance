import SwiftUI
import SwiftData
import Charts

struct AnalysisAIView: View {

    @Environment(\.colorScheme) var colorScheme
    var glassTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 3)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }


    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String
    @Binding var activeProfileID: String




    @Query(sort: \UserProfile.name) var profiles: [UserProfile]
    @Query(sort: \IncomeItem.title) var allIncomes: [IncomeItem]
    @Query(sort: \ExpenseItem.title) var allExpenses: [ExpenseItem]
    @Query(sort: \LoanItem.principalEUR, order: .reverse) var allLoans: [LoanItem]
    @Query(sort: \WealthPillar.currentValueEUR, order: .reverse) var allPillars: [WealthPillar]


    // Persisted verified Yahoo Finance watchlist & active ticker
    @AppStorage("analysisAI_selectedTicker") var selectedTicker: String = "^NDX"
    @AppStorage("analysisAI_horizon") var horizonRaw: String = AnalysisHorizon.swing.rawValue
    @AppStorage("analysisAI_watchlist") var watchlistRaw: String = "^NDX,URTH,NVDA,NFLX,NVO,^GSPC,^GDAXI"



    // Search autocomplete dropdown state
    @State var searchQuery: String = ""
    @State var searchResults: [YahooSearchResult] = []
    @State var isSearching: Bool = false
    @State var searchTask: Task<Void, Never>?











    // Timeline & Macro sensitivity state
    @State var activeCandles: [MacroHistoricalCandle] = []
    @State var timelineEvents: [MacroTimelineEvent] = []
    @State var selectedEvent: MacroTimelineEvent?
    @State var correlations: [CorrelationResult] = []
    @State var perfSnapshot: PerformanceSnapshot?
    @State var technicalReport: TechnicalAnalysisReport?
    @State var fundamentalReport: FundamentalAnalysisReport?
    @State var comparisonWindow: ComparisonWindow = .oneYear
    @State var deepDiveReport: FundamentalDeepDiveReport?
    @State var cachedFundamentals: [String: (snap: MacroAnalysisService.CompanyFundamentalsSnapshot, fetchedAt: Date)] = [:]
    @State var buyHoldSell: BuyHoldSellStats?
    @State var plainFactors: [PlainEnglishMacroFactor] = []





    // Macro + Geopolitical Summary state
    @State var summary: MacroGeoSummary?
    @State var cachedGeoNews: [WatchNewsItem] = []
    @State var cachedGeoNewsAt: Date?
    @State var cachedHistory: [String: (candles: [MacroHistoricalCandle], fetchedAt: Date)] = [:]
    @State var isLoading = false
    @State var statusMessage: String?
    var watchlistTickers: [String] {
        watchlistRaw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                tickerSelectorCard
                timelineCorrelationCard
                performanceAndBuyHoldSellCard
                technicalAnalysisCard
                fundamentalAnalysisCard
                macroSensitivityCard
                macroGeoSummaryCard
            }
            .padding()
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle("Analysis AI")
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
        .refreshable { await loadAnalysisData() }
        .task(id: selectedTicker) {
            await loadAnalysisData()
        }
        .onChange(of: horizonRaw) { _, _ in
            recalculateForCurrentHorizon()
        }
        .onChange(of: comparisonWindow) { _, _ in
            recalculateForCurrentHorizon()
            Task { await refreshFundamentalComparison() }
        }
    }
}
