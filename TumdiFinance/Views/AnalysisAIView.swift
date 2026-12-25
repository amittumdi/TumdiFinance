import SwiftUI
import SwiftData
import Charts

struct AnalysisAIView: View {
    @Environment(\.colorScheme) private var colorScheme
    private var glassTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 3)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String
    @Binding var activeProfileID: String

    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]
    @Query(sort: \NetWorthSnapshot.recordedAt) private var allSnapshots: [NetWorthSnapshot]
    @Query(sort: \IncomeItem.title) private var allIncomes: [IncomeItem]
    @Query(sort: \ExpenseItem.title) private var allExpenses: [ExpenseItem]
    @Query(sort: \LoanItem.principalEUR, order: .reverse) private var allLoans: [LoanItem]
    @Query(sort: \WealthPillar.currentValueEUR, order: .reverse) private var allPillars: [WealthPillar]

    // Persisted verified Yahoo Finance watchlist & active ticker
    @AppStorage("analysisAI_selectedTicker") private var selectedTicker: String = "^NDX"
    @AppStorage("analysisAI_horizon") private var horizonRaw: String = AnalysisHorizon.swing.rawValue
    @AppStorage("analysisAI_watchlist") private var watchlistRaw: String = "^NDX,URTH,NVDA,NFLX,NVO,^GSPC,^GDAXI"

    // Search autocomplete dropdown state
    @State private var searchQuery: String = ""
    @State private var searchResults: [YahooSearchResult] = []
    @State private var isSearching: Bool = false
    @State private var searchTask: Task<Void, Never>?

    // Timeline & Macro sensitivity state
    @State private var activeCandles: [MacroHistoricalCandle] = []
    @State private var timelineEvents: [MacroTimelineEvent] = []
    @State private var selectedEvent: MacroTimelineEvent?
    @State private var correlations: [CorrelationResult] = []
    @State private var perfSnapshot: PerformanceSnapshot?
    @State private var technicalReport: TechnicalAnalysisReport?
    @State private var fundamentalReport: FundamentalAnalysisReport?
    @State private var comparisonWindow: ComparisonWindow = .oneYear
    @State private var deepDiveReport: FundamentalDeepDiveReport?
    @State private var cachedFundamentals: [String: (snap: MacroAnalysisService.CompanyFundamentalsSnapshot, fetchedAt: Date)] = [:]
    @State private var buyHoldSell: BuyHoldSellStats?
    @State private var plainFactors: [PlainEnglishMacroFactor] = []

    // Macro + Geopolitical Summary state
    @State private var summary: MacroGeoSummary?
    @State private var cachedGeoNews: [WatchNewsItem] = []
    @State private var cachedGeoNewsAt: Date?
    @State private var cachedHistory: [String: (candles: [MacroHistoricalCandle], fetchedAt: Date)] = [:]
    @State private var isLoading = false
    @State private var statusMessage: String?

    private var watchlistTickers: [String] {
        watchlistRaw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        NavigationStack {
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

    // MARK: - 1. Yahoo Finance Ticker Selector (Verified Dropdown + Remove Wrong Entries)
    private var tickerSelectorCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Yahoo Finance Ticker Selector", systemImage: "magnifyingglass.circle.fill")
                    .font(.headline)
                Spacer()
                if isLoading || isSearching { ProgressView() }
                if watchlistTickers.count > 1 {
                    Button("Reset List") {
                        resetWatchlistToDefaults()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SleekBluePalette.negativeRed)
                }
            }

            // Watchlist chips with an inline (x) delete button to remove any wrong entry
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(watchlistTickers, id: \.self) { ticker in
                        let isSelected = (ticker == selectedTicker)
                        HStack(spacing: 6) {
                            Button {
                                selectedTicker = ticker
                                selectedEvent = nil
                            } label: {
                                Text(ticker)
                                    .font(.caption.bold())
                            }
                            .buttonStyle(.plain)

                            if watchlistTickers.count > 1 {
                                Button {
                                    removeTicker(ticker)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(isSelected ? SleekBluePalette.softSkyTint.opacity(0.9) : SleekBluePalette.navyMutedInk)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove \(ticker)")
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(isSelected ? SleekBluePalette.darkBlueInk : SleekBluePalette.softSkyTint)
                        .foregroundStyle(isSelected ? SleekBluePalette.softSkyTint : SleekBluePalette.darkBlueInk)
                        .overlay(
                            Capsule()
                                .stroke(isSelected ? SleekBluePalette.darkBlueInk : SleekBluePalette.borderBlue, lineWidth: 1)
                        )
                        .clipShape(Capsule())
                    }
                }
            }

            // Search box — instant local catalog + live Yahoo Finance autocomplete dropdown
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                TextField("Search stock or index (tap a result below)", text: $searchQuery)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onChange(of: searchQuery) { _, newValue in
                        triggerYahooSearch(for: newValue)
                    }

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                        searchResults = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(SleekBluePalette.softSkyTint)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            if !searchResults.isEmpty {
                VStack(spacing: 0) {
                    ForEach(searchResults) { result in
                        Button {
                            selectVerifiedTicker(result)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.symbol)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                                    Text(result.shortname)
                                        .font(.caption)
                                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(result.exchange.isEmpty ? result.quoteType : result.exchange)
                                    .font(.caption2.weight(.medium))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
                                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                                    .clipShape(Capsule())
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                        }
                        .buttonStyle(.plain)

                        if result.id != searchResults.last?.id {
                            Divider()
                                .padding(.leading, 12)
                        }
                    }
                }
                .background(SleekBluePalette.softSkyTint)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            } else if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSearching {
                Text("No matching Yahoo Finance ticker found. Try a different stock or index name.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - 2. Interactive Historical Event & Demand Correlation Timeline
    private var timelineCorrelationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("\(selectedTicker) Event & Demand Timeline (2Y)", systemImage: "waveform.path.ecg")
                    .font(.headline)
                Spacer()
                if let last = activeCandles.last {
                    Text(String(format: "%.2f", last.close))
                        .font(.system(.subheadline, design: .monospaced).bold())
                        .foregroundStyle(SleekBluePalette.royalBlue)
                }
            }

            if activeCandles.isEmpty {
                Text(isLoading ? "Loading historical series…" : "No price history yet. Pull down to refresh.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                    .frame(maxWidth: .infinity, minHeight: 160, alignment: .center)
            } else {
                Chart {
                    ForEach(activeCandles) { candle in
                        LineMark(
                            x: .value("Date", candle.date),
                            y: .value("Close", candle.close)
                        )
                        .foregroundStyle(SleekBluePalette.royalBlue)
                        .interpolationMethod(.catmullRom)
                    }

                    ForEach(timelineEvents) { ev in
                        if let price = ev.priceAtEvent {
                            PointMark(
                                x: .value("Event Date", ev.date),
                                y: .value("Price", price)
                            )
                            .foregroundStyle(eventColor(ev.category))
                            .symbolSize(selectedEvent?.id == ev.id ? 140 : 70)
                        }
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 190)
                .padding(.top, 4)

                if !timelineEvents.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(timelineEvents) { ev in
                                let active = selectedEvent?.id == ev.id
                                Button {
                                    selectedEvent = ev
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(eventColor(ev.category))
                                            .frame(width: 7, height: 7)
                                        Text("\(ev.date.formatted(.dateTime.month(.abbreviated).year(.twoDigits))) · \(ev.title)")
                                            .font(.caption2.weight(.semibold))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(active ? eventColor(ev.category).opacity(0.22) : Color(.tertiarySystemGroupedBackground))
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if let ev = selectedEvent ?? timelineEvents.last {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(ev.date.formatted(date: .abbreviated, time: .omitted)) — \(ev.title) (\(ev.category))")
                                .font(.caption.bold())
                            Text(ev.impactNote)
                                .font(.caption)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SleekBluePalette.softSkyTint)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - 3A. Performance & Buy / Hold / Sell Outlook (Beginner-Friendly)
    private var performanceAndBuyHoldSellCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Outlook & Buy / Hold / Sell", systemImage: "gauge.with.dots.needle.67percent")
                    .font(.headline)
                Spacer()
                if let stats = buyHoldSell {
                    Text(stats.verdict)
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(verdictColor(stats.verdict).opacity(0.16))
                        .foregroundStyle(verdictColor(stats.verdict))
                        .clipShape(Capsule())
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Picker("Horizon", selection: $horizonRaw) {
                    ForEach(AnalysisHorizon.allCases) { h in
                        Text(h.title).tag(h.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                Text(selectedHorizon.shortSubtitle)
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }

            if let perf = perfSnapshot {
                // Past & Current Performance Pills
                HStack(spacing: 8) {
                    perfPill("1M", perf.return1M)
                    perfPill("3M", perf.return3M)
                    perfPill("1Y", perf.return1Y)
                    perfPill("2Y", perf.return2Y)
                }

                // 52-Week Range Bar
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("52-Week Range")
                            .font(.caption.bold())
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                        Spacer()
                        Text(String(format: "%.2f – %.2f", perf.week52Low, perf.week52High))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    GeometryReader { geo in
                        let dotX = max(4, min(geo.size.width - 4, perf.positionIn52WRange * geo.size.width))
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color(.tertiarySystemGroupedBackground))
                                .frame(height: 8)
                            Capsule()
                                .fill(SleekBluePalette.royalBlue.opacity(0.35))
                                .frame(width: dotX, height: 8)
                            Circle()
                                .fill(SleekBluePalette.royalBlue)
                                .frame(width: 12, height: 12)
                                .offset(x: dotX - 6)
                        }
                    }
                    .frame(height: 12)
                }
            }

            if let stats = buyHoldSell {
                // Stacked Buy / Hold / Sell Bar
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(SleekBluePalette.positiveGreen)
                                .frame(width: max(4, geo.size.width * CGFloat(stats.buyPct) / 100))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.orange)
                                .frame(width: max(4, geo.size.width * CGFloat(stats.holdPct) / 100))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(SleekBluePalette.negativeRed)
                                .frame(width: max(4, geo.size.width * CGFloat(stats.sellPct) / 100))
                        }
                    }
                    .frame(height: 12)

                    HStack {
                        Label("Buy \(stats.buyPct)%", systemImage: "circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(SleekBluePalette.positiveGreen)
                        Spacer()
                        Label("Hold \(stats.holdPct)%", systemImage: "circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.orange)
                        Spacer()
                        Label("Sell \(stats.sellPct)%", systemImage: "circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(SleekBluePalette.negativeRed)
                    }
                }

                Text(stats.summary)
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SleekBluePalette.softSkyTint)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                // What Might Happen Next (3 Scenarios)
                VStack(alignment: .leading, spacing: 8) {
                    Text("What Might Happen Next")
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                    scenarioRow(title: "Bull Case", text: stats.bullScenario, color: SleekBluePalette.positiveGreen, icon: "arrow.up.right.circle.fill")
                    scenarioRow(title: "Base Case", text: stats.baseScenario, color: .orange, icon: "arrow.right.circle.fill")
                    scenarioRow(title: "Risk Case", text: stats.riskScenario, color: SleekBluePalette.negativeRed, icon: "arrow.down.right.circle.fill")
                }

                Text("Note: Signal percentages are generated from price trends, macro links, and news headlines—not guaranteed financial advice.")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            } else {
                Text(isLoading ? "Calculating Buy / Hold / Sell outlook…" : "Pull down to refresh outlook.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - 3C. Technical Analysis (Trend, Moving Averages, RSI, MACD & Levels)
    private var technicalAnalysisCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Technical Analysis (\(selectedTicker))", systemImage: "chart.xyaxis.line")
                    .font(.headline)
                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                Spacer()
                if let tech = technicalReport {
                    Text("\(tech.trendRegime) · \(tech.momentumScore)/100")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(SleekBluePalette.softSkyTint, in: Capsule())
                        .foregroundStyle(SleekBluePalette.royalBlue)
                        .monospacedDigit()
                }
            }

            if let tech = technicalReport {
                let zones = MacroCorrelationEngine.buildTechnicalZoneBreakdown(tech: tech, horizon: selectedHorizon)

                VStack(spacing: 6) {
                    zoneStatusRow(title: "Trend Structure", status: zones.trendStatus, tone: zones.trendTone)
                    zoneStatusRow(title: "Momentum (RSI/MACD)", status: zones.momentumStatus, tone: zones.momentumTone)
                    zoneStatusRow(title: "Volatility & Drawdown", status: zones.riskStatus, tone: zones.riskTone)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    metricBox("RSI (14)", String(format: "%.1f", tech.rsi14), rsiBadge(tech.rsi14))
                    metricBox("MACD Hist", String(format: "%+.2f%%", tech.macdHistogram), tech.macdHistogram >= 0 ? "Bullish" : "Bearish")
                    metricBox("Weekly Vol", String(format: "%.1f%%", tech.atrPct14), "ATR Proxy")
                    metricBox("SMA 20", String(format: "%.2f", tech.sma20), tech.latestClose >= tech.sma20 ? "Above" : "Below")
                    metricBox("SMA 50", String(format: "%.2f", tech.sma50), tech.latestClose >= tech.sma50 ? "Above" : "Below")
                    if let s200 = tech.sma200 {
                        metricBox("SMA 200", String(format: "%.2f", s200), tech.latestClose >= s200 ? "Above" : "Below")
                    } else {
                        metricBox("52W Drawdown", String(format: "%.1f%%", tech.drawdownFromHighPct), "From Peak")
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Support Zone")
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                        Text(String(format: "%.2f", tech.supportLevel))
                            .font(.subheadline.bold())
                            .foregroundStyle(SleekBluePalette.darkBlueInk)
                            .monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Resistance Zone")
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                        Text(String(format: "%.2f", tech.resistanceLevel))
                            .font(.subheadline.bold())
                            .foregroundStyle(SleekBluePalette.darkBlueInk)
                            .monospacedDigit()
                    }
                }
                .padding(10)
                .background(SleekBluePalette.crispIceBlue)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Investor Takeaway (\(selectedHorizon.title))")
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    Text(zones.investorTakeaway)
                        .font(.caption)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                    Text(tech.technicalSummary)
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SleekBluePalette.softSkyTint.opacity(0.65))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Text(isLoading ? "Computing moving averages, RSI & trend structure…" : "Pull down to compute technical indicators.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - 3D. Fundamental, Valuation, Policy & Peer Competitor Analysis
    private var fundamentalAnalysisCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Fundamental & Policy Analysis", systemImage: "building.2.fill")
                        .font(.headline)
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    if let dive = deepDiveReport {
                        Text(dive.dataSourceLabel)
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                }
                Spacer()
                if let fund = fundamentalReport {
                    Text(fund.valuationStance)
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(SleekBluePalette.softSkyTint, in: Capsule())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                }
            }

            if !activeCandles.isEmpty, let firstD = activeCandles.first?.date, let lastD = activeCandles.last?.date {
                let df = DateFormatter()
                let _ = (df.dateStyle = .medium, df.timeStyle = .none)
                Text("Loaded history for \(selectedTicker): \(activeCandles.count) pts (\(df.string(from: firstD)) -> \(df.string(from: lastD)))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }

            if let dive = deepDiveReport, let fund = fundamentalReport {
                HStack(spacing: 8) {
                    scorePill("Fund. Quality", "\(fund.earningsQualityScore)/100")
                    scorePill("Macro Resil.", "\(fund.macroResilienceScore)/100")
                    scorePill("Policy Shield", "\(fund.policyExposureScore)/100")
                }

                Picker("Comparison Window", selection: $comparisonWindow) {
                    ForEach(ComparisonWindow.allCases) { w in
                        Text(w.title).tag(w)
                    }
                }
                .pickerStyle(.segmented)



                // Green / Amber / Red Fundamental Metric Tiles
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(dive.metrics) { tile in
                        let col = indicatorColor(tile.tone)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Circle()
                                    .fill(col)
                                    .frame(width: 8, height: 8)
                                Text(tile.label)
                                    .font(.caption2.bold())
                                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                                    .lineLimit(1)
                            }
                            Text(tile.value)
                                .font(.caption.bold())
                                .foregroundStyle(SleekBluePalette.darkBlueInk)
                                .monospacedDigit()
                            Text(tile.badgeText)
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(col.opacity(0.14), in: Capsule())
                                .foregroundStyle(col)
                            Text(tile.explanation)
                                .font(.system(size: 10))
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(SleekBluePalette.crispIceBlue)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(col.opacity(0.35), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }

                // Peer / Competitor Comparison Block
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Competitor & Peer Check: \(dive.targetSymbol) vs. \(dive.peerName)")
                            .font(.caption.bold())
                            .foregroundStyle(SleekBluePalette.darkBlueInk)
                    }

                    ForEach(dive.peerRows) { row in
                        let tCol = indicatorColor(row.targetTone)
                        let pCol = indicatorColor(row.peerTone)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(row.metric)
                                    .font(.caption.bold())
                                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                                Spacer()
                                Text("\(dive.targetSymbol): \(row.targetValue)")
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(tCol.opacity(0.14), in: Capsule())
                                    .foregroundStyle(tCol)
                                    .monospacedDigit()
                                Text("\(dive.peerSymbol): \(row.peerValue)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(pCol.opacity(0.14), in: Capsule())
                                    .foregroundStyle(pCol)
                                    .monospacedDigit()
                            }
                            Text(row.insight)
                                .font(.caption2)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                        .padding(8)
                        .background(SleekBluePalette.pureWhite)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 0.8))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                .padding(10)
                .background(SleekBluePalette.crispIceBlue)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Key Fundamental & Macro Supports")
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    ForEach(fund.keyStrengths, id: \.self) { item in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                                .font(.caption)
                                .foregroundStyle(SleekBluePalette.positiveGreen)
                                .padding(.top, 1)
                            Text(item)
                                .font(.caption)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Key Risks, Rates & Policy Watchpoints")
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    ForEach(fund.keyRisks, id: \.self) { item in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .padding(.top, 1)
                            Text(item)
                                .font(.caption)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(dive.headlineSummary)
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    Text(dive.policyAndMacroTakeaway)
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SleekBluePalette.crispIceBlue)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Text(isLoading ? "Evaluating fundamentals, competitor comparison & policy exposure…" : "Pull down to load fundamental analysis.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func zoneStatusRow(title: String, status: String, tone: IndicatorTone) -> some View {
        let col = indicatorColor(tone)
        return HStack {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(SleekBluePalette.darkBlueInk)
            Spacer()
            Text(status)
                .font(.caption2.bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(col.opacity(0.14), in: Capsule())
                .foregroundStyle(col)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(SleekBluePalette.crispIceBlue)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func indicatorColor(_ tone: IndicatorTone) -> Color {
        switch tone {
        case .green: return .green
        case .amber: return .orange
        case .red: return .red
        }
    }

    private func scorePill(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
                .lineLimit(1)
            Text(value)
                .font(.caption.bold())
                .foregroundStyle(SleekBluePalette.darkBlueInk)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .background(SleekBluePalette.crispIceBlue)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func metricBox(_ title: String, _ value: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            Text(value)
                .font(.caption.bold())
                .foregroundStyle(SleekBluePalette.darkBlueInk)
                .monospacedDigit()
            Text(subtitle)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(SleekBluePalette.royalBlue)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(SleekBluePalette.crispIceBlue)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func rsiBadge(_ rsi: Double) -> String {
        if rsi >= 70 { return "Overbought" }
        if rsi <= 30 { return "Oversold" }
        return "Neutral Zone"
    }

    // MARK: - 3B. What Influences This Stock? (Plain-English Macro & Policy Factors)
    private var macroSensitivityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Label("What Influences \(selectedTicker)?", systemImage: "globe.europe.africa.fill")
                    .font(.headline)
                Text("Plain-English summary of how interest rates, oil, global stress, and the overall market affect this pick.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }

            if plainFactors.isEmpty {
                Text(isLoading ? "Analyzing macro factors…" : "Pull down to load macro & policy drivers.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            } else {
                ForEach(plainFactors) { factor in
                    let toneCol = toneColor(factor.tone)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: factor.icon)
                                .font(.caption)
                                .foregroundStyle(toneCol)
                            Text(factor.title)
                                .font(.subheadline.bold())
                            Spacer()
                            Text(factor.impactLabel)
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(toneCol.opacity(0.15))
                                .foregroundStyle(toneCol)
                                .clipShape(Capsule())
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color(.tertiarySystemGroupedBackground))
                                    .frame(height: 6)
                                Capsule()
                                    .fill(toneCol)
                                    .frame(width: max(10, geo.size.width * factor.strengthFraction), height: 6)
                            }
                        }
                        .frame(height: 6)

                        Text(factor.explanation)
                            .font(.caption)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    .padding(10)
                    .background(SleekBluePalette.crispIceBlue)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func perfPill(_ label: String, _ pct: Double) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            Text(String(format: "%+.1f%%", pct))
                .font(.caption.bold())
                .foregroundStyle(pct >= 0 ? SleekBluePalette.positiveGreen : SleekBluePalette.negativeRed)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(SleekBluePalette.softSkyTint)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func scenarioRow(title: String, text: String, color: Color, icon: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(color)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption.bold())
                    .foregroundStyle(color)
                Text(text)
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
    }

    private var selectedHorizon: AnalysisHorizon {
        AnalysisHorizon(rawValue: horizonRaw) ?? .swing
    }

    private func toneColor(_ tone: FactorTone) -> Color {
        switch tone {
        case .supporting: return .green
        case .negativelyImpacting: return .red
        case .sideways: return .orange
        }
    }

    private func getCachedFundamentals(symbol: String, candles: [MacroHistoricalCandle]) async -> MacroAnalysisService.CompanyFundamentalsSnapshot {
        if let hit = cachedFundamentals[symbol], Date().timeIntervalSince(hit.fetchedAt) < 300 {
            return hit.snap
        }
        let fresh = await MacroAnalysisService.shared.fetchCompanyFundamentals(symbol: symbol, candles: candles)
        cachedFundamentals[symbol] = (fresh, Date())
        return fresh
    }

    private func refreshFundamentalComparison() async {
        let peerInfo = MacroCorrelationEngine.peerSymbolAndName(for: selectedTicker)
        let targetCandles = activeCandles.isEmpty ? ((try? await fetchCachedHistory(symbol: selectedTicker)) ?? []) : activeCandles
        let peerCandles = (try? await fetchCachedHistory(symbol: peerInfo.symbol)) ?? []

        let targetFund = await getCachedFundamentals(symbol: selectedTicker, candles: targetCandles)
        let peerFund = await getCachedFundamentals(symbol: peerInfo.symbol, candles: peerCandles)

        let winRet = MacroCorrelationEngine.returnOverWindow(candles: targetCandles, window: comparisonWindow)
        let peerWinRet = MacroCorrelationEngine.returnOverWindow(candles: peerCandles, window: comparisonWindow)

        deepDiveReport = MacroCorrelationEngine.computeFundamentalDeepDive(
            ticker: selectedTicker,
            window: comparisonWindow,
            perf: perfSnapshot,
            tech: technicalReport,
            correlations: correlations,
            news: cachedGeoNews,
            horizon: selectedHorizon,
            targetFund: targetFund,
            peerFund: peerFund,
            windowReturnPct: winRet,
            peerWindowReturnPct: peerWinRet
        )
    }

    private func recalculateForCurrentHorizon() {
        guard !correlations.isEmpty || perfSnapshot != nil || technicalReport != nil else { return }
        plainFactors = correlations.map {
            MacroCorrelationEngine.plainEnglishFactor(
                driverSymbol: $0.driverSymbol,
                r: $0.coefficient,
                ticker: selectedTicker,
                horizon: selectedHorizon
            )
        }
        let fund = MacroCorrelationEngine.computeFundamentalAnalysis(
            ticker: selectedTicker,
            perf: perfSnapshot,
            correlations: correlations,
            news: cachedGeoNews,
            horizon: selectedHorizon
        )
        fundamentalReport = fund
        let winRet = MacroCorrelationEngine.returnOverWindow(candles: activeCandles, window: comparisonWindow)
        deepDiveReport = MacroCorrelationEngine.computeFundamentalDeepDive(
            ticker: selectedTicker,
            window: comparisonWindow,
            perf: perfSnapshot,
            tech: technicalReport,
            correlations: correlations,
            news: cachedGeoNews,
            horizon: selectedHorizon,
            targetFund: cachedFundamentals[selectedTicker]?.snap,
            peerFund: cachedFundamentals[MacroCorrelationEngine.peerSymbolAndName(for: selectedTicker).symbol]?.snap,
            windowReturnPct: winRet,
            peerWindowReturnPct: nil
        )
        buyHoldSell = MacroCorrelationEngine.buildComprehensiveBuyHoldSellStats(
            ticker: selectedTicker,
            perf: perfSnapshot,
            technical: technicalReport,
            fundamental: fund,
            correlations: correlations,
            news: cachedGeoNews,
            horizon: selectedHorizon
        )
    }

    private func verdictColor(_ verdict: String) -> Color {
        if verdict.contains("Buy") { return .green }
        if verdict.contains("Sell") || verdict.contains("Caution") || verdict.contains("Reduce") { return .red }
        return .orange
    }

    // MARK: - 4. Macro, Geopolitics & Stocks to Watch Summary
    private var macroGeoSummaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Macro & Geopolitical Summary · Stocks to Watch", systemImage: "sparkles")
                .font(.headline)

            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if let summary {
                Text(summary.headline)
                    .font(.subheadline.bold())

                VStack(alignment: .leading, spacing: 6) {
                    Text(summary.macroOverview)
                        .font(.caption)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                    Text(summary.geoOverview)
                        .font(.caption)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SleekBluePalette.softSkyTint)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(spacing: 8) {
                    ForEach(summary.stocksToWatch) { stock in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(stock.symbol)
                                        .font(.subheadline.bold())
                                    Text(stock.name)
                                        .font(.caption)
                                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                                }
                                Text(stock.reason)
                                    .font(.caption)
                                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                            }
                            Spacer()
                            Text(stock.stance)
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(stanceColor(stock.stance).opacity(0.16))
                                .foregroundStyle(stanceColor(stock.stance))
                                .clipShape(Capsule())
                        }
                        .padding(10)
                        .background(SleekBluePalette.softSkyTint)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            } else {
                Text(isLoading ? "Synthesizing macro, geopolitical, and sensitivity signals…" : "Pull down to generate the summary.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Helpers
    private func removeTicker(_ ticker: String) {
        let list = watchlistTickers.filter { $0 != ticker }
        guard !list.isEmpty else { return }
        watchlistRaw = list.joined(separator: ",")
        if selectedTicker == ticker {
            selectedTicker = list[0]
            selectedEvent = nil
        }
    }

    private func resetWatchlistToDefaults() {
        let defaults = ["^NDX", "URTH", "NVDA", "NFLX", "NVO", "^GSPC", "^GDAXI"]
        watchlistRaw = defaults.joined(separator: ",")
        selectedTicker = "^NDX"
        selectedEvent = nil
        searchQuery = ""
        searchResults = []
    }

    private func triggerYahooSearch(for query: String) {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchResults = []
            isSearching = false
            return
        }

        // 1. Show instant local catalog matches right away (even on 1 character)
        let lower = trimmed.lowercased()
        searchResults = MacroAnalysisService.popularCatalog.filter {
            $0.symbol.lowercased().contains(lower) || $0.shortname.lowercased().contains(lower)
        }

        // 2. Skip live network hit for 1-char queries; debounce 350ms to prevent typing lag
        guard trimmed.count >= 3 else {
            isSearching = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            isSearching = true
            defer { isSearching = false }
            if let results = try? await MacroAnalysisService.shared.searchTickers(query: trimmed),
               !Task.isCancelled, !results.isEmpty {
                searchResults = results
            }
        }
    }

    private func selectVerifiedTicker(_ item: YahooSearchResult) {
        var list = watchlistTickers
        let sym = item.symbol.uppercased()
        if !list.contains(sym) {
            list.insert(sym, at: 0)
            watchlistRaw = list.joined(separator: ",")
        }
        searchQuery = ""
        searchResults = []
        selectedTicker = sym
        selectedEvent = nil
    }

    private func corrColor(_ r: Double) -> Color {
        if r >= 0.2 { return .green }
        if r <= -0.2 { return .red }
        return .orange
    }

    private func eventColor(_ category: String) -> Color {
        switch category {
        case "Demand": return .green
        case "Rates": return .red
        default: return .orange
        }
    }

    private func stanceColor(_ stance: String) -> Color {
        if stance.contains("Bullish") { return .green }
        if stance.contains("Defensive") { return .purple }
        return .orange
    }

    private func fetchCachedHistory(symbol: String) async throws -> [MacroHistoricalCandle] {
        if let hit = cachedHistory[symbol], Date().timeIntervalSince(hit.fetchedAt) < 900, !hit.candles.isEmpty {
            return hit.candles
        }
        let fresh = (try? await MacroAnalysisService.shared.fetchHistory(symbol: symbol, range: "5y", interval: "1wk")) ?? []
        cachedHistory[symbol] = (fresh, Date())
        return fresh
    }

    private func loadAnalysisData() async {
        isLoading = true
        defer { isLoading = false }

        var fetchedNews: [WatchNewsItem] = cachedGeoNews

        do {
            async let target = fetchCachedHistory(symbol: selectedTicker)
            async let tnx = fetchCachedHistory(symbol: "^TNX")
            async let oil = fetchCachedHistory(symbol: "CL=F")
            async let gold = fetchCachedHistory(symbol: "GC=F")
            async let spx = fetchCachedHistory(symbol: "^GSPC")

            let (targetC, tnxC, oilC, goldC, spxC) = try await (target, tnx, oil, gold, spx)

            activeCandles = targetC
            timelineEvents = MacroCorrelationEngine.extractTimelineEvents(from: targetC)
            selectedEvent = timelineEvents.last

            let rTnx = MacroCorrelationEngine.pearsonCorrelation(seriesA: targetC.map(\.close), seriesB: tnxC.map(\.close))
            let rOil = MacroCorrelationEngine.pearsonCorrelation(seriesA: targetC.map(\.close), seriesB: oilC.map(\.close))
            let rGold = MacroCorrelationEngine.pearsonCorrelation(seriesA: targetC.map(\.close), seriesB: goldC.map(\.close))
            let rSpx = MacroCorrelationEngine.pearsonCorrelation(seriesA: targetC.map(\.close), seriesB: spxC.map(\.close))

            correlations = [
                CorrelationResult(asset: selectedTicker, driver: "10Y US Yield (^TNX)", driverSymbol: "^TNX", coefficient: rTnx, regimeNote: MacroCorrelationEngine.interpret(r: rTnx)),
                CorrelationResult(asset: selectedTicker, driver: "Crude Oil (CL=F)", driverSymbol: "CL=F", coefficient: rOil, regimeNote: MacroCorrelationEngine.interpret(r: rOil)),
                CorrelationResult(asset: selectedTicker, driver: "Gold (GC=F)", driverSymbol: "GC=F", coefficient: rGold, regimeNote: MacroCorrelationEngine.interpret(r: rGold)),
                CorrelationResult(asset: selectedTicker, driver: "S&P 500 (^GSPC)", driverSymbol: "^GSPC", coefficient: rSpx, regimeNote: MacroCorrelationEngine.interpret(r: rSpx))
            ]
            statusMessage = nil
        } catch {
            statusMessage = "Market data temporarily rate-limited; pull to retry."
        }

        if cachedGeoNews.isEmpty || (cachedGeoNewsAt.map { Date().timeIntervalSince($0) > 300 } ?? true) {
            do {
                fetchedNews = try await MacroAnalysisService.shared.fetchGeopoliticalWatchNews()
                cachedGeoNewsAt = Date()
            } catch {
                // Keep previous cached headlines; summary still synthesizes macro signals
            }
        }

        cachedGeoNews = fetchedNews
        perfSnapshot = MacroCorrelationEngine.computePerformanceSnapshot(candles: activeCandles)
        technicalReport = MacroCorrelationEngine.computeTechnicalAnalysis(candles: activeCandles, ticker: selectedTicker)
        recalculateForCurrentHorizon()
        await refreshFundamentalComparison()
        summary = MacroCorrelationEngine.buildMacroGeoSummary(
            selectedTicker: selectedTicker,
            targetCandles: activeCandles,
            correlations: correlations,
            news: fetchedNews
        )
    }

}
