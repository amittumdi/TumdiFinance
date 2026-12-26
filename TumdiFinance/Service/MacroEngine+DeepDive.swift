import Foundation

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
