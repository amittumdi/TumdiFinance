import Foundation

nonisolated enum MacroCorrelationEngine {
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

    static func pearsonCorrelation(seriesA: [Double], seriesB: [Double]) -> Double? {
        let n = min(seriesA.count, seriesB.count)
        guard n > 5 else { return nil }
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
        return den > 0 ? num / den : nil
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
        let _ = correlations.first(where: { $0.driverSymbol == "GC=F" })?.coefficient ?? 0

        func link(_ symbol: String) -> String {
            correlations.first(where: { $0.driverSymbol == symbol }).map { String(format: "%+.2f", $0.coefficient) } ?? "N/A"
        }
        let momentum = targetCandles.count > 12 ? String(format: "%+.1f%%", mom12W) : "N/A"
        let macroOverview = "\(selectedTicker) shows \(momentum) 12W momentum. Yield link (^TNX) is \(link("^TNX")), oil link (CL=F) is \(link("CL=F")), and gold hedge link (GC=F) is \(link("GC=F"))."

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
