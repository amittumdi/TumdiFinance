import SwiftUI
import SwiftData
import Charts

extension AnalysisAIView {
    var selectedHorizon: AnalysisHorizon {
        AnalysisHorizon(rawValue: horizonRaw) ?? .swing
    }

    func getCachedFundamentals(symbol: String, candles: [MacroHistoricalCandle]) async -> MacroAnalysisService.CompanyFundamentalsSnapshot {
        if let hit = cachedFundamentals[symbol], Date().timeIntervalSince(hit.fetchedAt) < 300 {
            return hit.snap
        }
        let fresh = await MacroAnalysisService.shared.fetchCompanyFundamentals(symbol: symbol, candles: candles)
        cachedFundamentals[symbol] = (fresh, Date())
        return fresh
    }

    func refreshFundamentalComparison() async {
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

    func recalculateForCurrentHorizon() {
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

    func fetchCachedHistory(symbol: String) async throws -> [MacroHistoricalCandle] {
        if let hit = cachedHistory[symbol], Date().timeIntervalSince(hit.fetchedAt) < 900, !hit.candles.isEmpty {
            return hit.candles
        }
        let fresh = (try? await MacroAnalysisService.shared.fetchHistory(symbol: symbol, range: "5y", interval: "1wk")) ?? []
        cachedHistory[symbol] = (fresh, Date())
        return fresh
    }

    func loadAnalysisData() async {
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

            let drivers: [(String, String, Double?)] = [
                ("10Y US Yield (^TNX)", "^TNX", rTnx),
                ("Crude Oil (CL=F)", "CL=F", rOil),
                ("Gold (GC=F)", "GC=F", rGold),
                ("S&P 500 (^GSPC)", "^GSPC", rSpx)
            ]
            correlations = drivers.compactMap { driver, symbol, r in
                r.map { CorrelationResult(asset: selectedTicker, driver: driver, driverSymbol: symbol, coefficient: $0, regimeNote: MacroCorrelationEngine.interpret(r: $0)) }
            }
            statusMessage = targetC.isEmpty ? "Market data unavailable; pull to retry." : nil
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
