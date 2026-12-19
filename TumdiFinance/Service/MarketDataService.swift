import Foundation
import Combine

struct WorldIndexSnapshot: Identifiable {
    let id = UUID()
    let symbol: String
    let name: String
    let region: String
    var currentPrice: Double
    var dailyChangePct: Double
    var oneYearReturnPct: Double
    let cagr5Y: Double
    let cagr10Y: Double
    let cagr20Y: Double
    let cagr30Y: Double
}

@MainActor
final class MarketDataService: ObservableObject {
    @Published var indices: [WorldIndexSnapshot] = MarketDataService.baselineIndices
    @Published var eurInrRate: Double = 98.50
    @Published var isLoading = false
    @Published var lastUpdated: Date?

    /// Historical rolling benchmarks anchored from Index_Comparison sheet
    static let baselineIndices: [WorldIndexSnapshot] = [
        WorldIndexSnapshot(symbol: "^GSPC", name: "S&P 500", region: "USA", currentPrice: 5950, dailyChangePct: 0.42, oneYearReturnPct: 18.2, cagr5Y: 13.4, cagr10Y: 11.8, cagr20Y: 9.8, cagr30Y: 9.1),
        WorldIndexSnapshot(symbol: "^NDX", name: "Nasdaq 100", region: "USA", currentPrice: 21400, dailyChangePct: 0.65, oneYearReturnPct: 24.5, cagr5Y: 17.8, cagr10Y: 16.5, cagr20Y: 14.1, cagr30Y: 12.8),
        WorldIndexSnapshot(symbol: "^NSEI", name: "NIFTY 50", region: "India", currentPrice: 24650, dailyChangePct: -0.18, oneYearReturnPct: 14.1, cagr5Y: 14.9, cagr10Y: 12.6, cagr20Y: 13.2, cagr30Y: 12.0),
        WorldIndexSnapshot(symbol: "^BSESN", name: "BSE Sensex 30", region: "India", currentPrice: 81200, dailyChangePct: -0.12, oneYearReturnPct: 13.4, cagr5Y: 14.2, cagr10Y: 12.3, cagr20Y: 12.9, cagr30Y: 12.1),
        WorldIndexSnapshot(symbol: "URTH", name: "MSCI World", region: "Global", currentPrice: 158.4, dailyChangePct: 0.28, oneYearReturnPct: 15.8, cagr5Y: 11.9, cagr10Y: 10.4, cagr20Y: 8.6, cagr30Y: 8.1),
        WorldIndexSnapshot(symbol: "EEM", name: "MSCI EM", region: "Emerging", currentPrice: 44.2, dailyChangePct: 0.14, oneYearReturnPct: 9.3, cagr5Y: 4.5, cagr10Y: 5.2, cagr20Y: 6.4, cagr30Y: 6.9),
        WorldIndexSnapshot(symbol: "^GDAXI", name: "DAX 40", region: "Germany", currentPrice: 20150, dailyChangePct: 0.31, oneYearReturnPct: 16.7, cagr5Y: 9.6, cagr10Y: 7.4, cagr20Y: 7.8, cagr30Y: 7.5)
    ]

    func refreshLiveQuotes() async {
        isLoading = true
        defer { isLoading = false }

        if let fxQuote = await fetchYahooChart(symbol: "EURINR=X") {
            self.eurInrRate = fxQuote.price
        }

        for idx in indices.indices {
            let sym = indices[idx].symbol
            if let q = await fetchYahooChart(symbol: sym) {
                indices[idx].currentPrice = q.price
                indices[idx].dailyChangePct = q.dailyPct
                indices[idx].oneYearReturnPct = q.yearlyPct
            }
        }
        lastUpdated = Date()
    }

    private func fetchYahooChart(symbol: String) async -> (price: Double, dailyPct: Double, yearlyPct: Double)? {
        let encoded = symbol.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? symbol
        guard let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encoded)?interval=1d&range=1y") else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            guard let chart = json?["chart"] as? [String: Any],
                  let results = chart["result"] as? [[String: Any]],
                  let first = results.first,
                  let meta = first["meta"] as? [String: Any],
                  let price = meta["regularMarketPrice"] as? Double else { return nil }

            let prevClose = (meta["previousClose"] as? Double) ?? (meta["chartPreviousClose"] as? Double) ?? price
            let dailyPct = prevClose > 0 ? ((price - prevClose) / prevClose) * 100.0 : 0

            var yearlyPct = dailyPct
            if let indicators = first["indicators"] as? [String: Any],
               let quoteArr = indicators["quote"] as? [[String: Any]],
               let closes = quoteArr.first?["close"] as? [Double?],
               let firstValid = closes.compactMap({ $0 }).first, firstValid > 0 {
                yearlyPct = ((price - firstValid) / firstValid) * 100.0
            }
            return (price, dailyPct, yearlyPct)
        } catch {
            return nil
        }
    }
}
