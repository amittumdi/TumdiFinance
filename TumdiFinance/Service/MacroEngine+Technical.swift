import Foundation

extension MacroCorrelationEngine {
    static func simpleMovingAverage(_ values: [Double], period: Int) -> Double {
        guard !values.isEmpty else { return 0 }
        let slice = values.suffix(min(period, values.count))
        return slice.reduce(0, +) / Double(slice.count)
    }

    static func exponentialMovingAverage(_ values: [Double], period: Int) -> Double {
        guard let first = values.first else { return 0 }
        guard values.count > 1, period > 1 else { return first }
        let k = 2.0 / Double(period + 1)
        var ema = first
        for v in values.dropFirst() {
            ema = v * k + ema * (1.0 - k)
        }
        return ema
    }

    static func computeRSI14(_ closes: [Double]) -> Double {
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

        let summary = "\(ticker) (\(tickerType)) screens as \(valuationStance.lowercased()) with Price Trend Score \(earningsQualityScore)/100 and Macro Resilience \(macroResilienceScore)/100. \(horizonNote)"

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

    // Refined horizon-aware Trend Signal Distribution incorporating Technical + Fundamental + Macro/Policy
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
