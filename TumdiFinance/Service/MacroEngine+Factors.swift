import Foundation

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
            return2Y: candles.count > 104 ? ret(weeksAgo: 104) : nil,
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
