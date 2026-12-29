import Foundation

/// A share, ETF or index the person has saved or compares against.
nonisolated struct SavedInstrument: Codable, Hashable, Identifiable, Sendable {
    let symbol: String
    let name: String
    var id: String { symbol }

    static let sp500 = SavedInstrument(symbol: "^GSPC", name: "S&P 500")
    static let nasdaq100 = SavedInstrument(symbol: "^NDX", name: "Nasdaq-100")
    static let dax = SavedInstrument(symbol: "^GDAXI", name: "DAX")
    static let nifty50 = SavedInstrument(symbol: "^NSEI", name: "Nifty 50")
    static let ftse100 = SavedInstrument(symbol: "^FTSE", name: "FTSE 100")
    static let commonIndices = [sp500, nasdaq100, dax, nifty50, ftse100]
}

/// What one instrument is compared with. Nil means that column is left out.
nonisolated struct PeerChoice: Codable, Equatable, Sendable {
    var index: SavedInstrument?
    var competitor: SavedInstrument?
}

/// Starting suggestions for well-known shares. The person can change both.
nonisolated enum PeerSuggestions {
    private static func peer(_ symbol: String, _ name: String) -> SavedInstrument {
        SavedInstrument(symbol: symbol, name: name)
    }

    private static let known: [String: PeerChoice] = {
        let ndx = SavedInstrument.nasdaq100, spx = SavedInstrument.sp500
        let dax = SavedInstrument.dax, nifty = SavedInstrument.nifty50
        return [
            "NFLX": PeerChoice(index: ndx, competitor: peer("DIS", "Walt Disney")),
            "DIS": PeerChoice(index: spx, competitor: peer("NFLX", "Netflix")),
            "AAPL": PeerChoice(index: ndx, competitor: peer("MSFT", "Microsoft")),
            "MSFT": PeerChoice(index: ndx, competitor: peer("AAPL", "Apple")),
            "NVDA": PeerChoice(index: ndx, competitor: peer("AMD", "AMD")),
            "AMD": PeerChoice(index: ndx, competitor: peer("NVDA", "NVIDIA")),
            "GOOGL": PeerChoice(index: ndx, competitor: peer("META", "Meta")),
            "META": PeerChoice(index: ndx, competitor: peer("GOOGL", "Alphabet")),
            "AMZN": PeerChoice(index: ndx, competitor: peer("WMT", "Walmart")),
            "TSLA": PeerChoice(index: ndx, competitor: peer("GM", "General Motors")),
            "PEP": PeerChoice(index: ndx, competitor: peer("KO", "Coca-Cola")),
            "KO": PeerChoice(index: spx, competitor: peer("PEP", "PepsiCo")),
            "JPM": PeerChoice(index: spx, competitor: peer("BAC", "Bank of America")),
            "V": PeerChoice(index: spx, competitor: peer("MA", "Mastercard")),
            "MA": PeerChoice(index: spx, competitor: peer("V", "Visa")),
            "MCD": PeerChoice(index: spx, competitor: peer("SBUX", "Starbucks")),
            "SBUX": PeerChoice(index: ndx, competitor: peer("MCD", "McDonald's")),
            "SAP.DE": PeerChoice(index: dax, competitor: peer("ORCL", "Oracle")),
            "BMW.DE": PeerChoice(index: dax, competitor: peer("MBG.DE", "Mercedes-Benz")),
            "MBG.DE": PeerChoice(index: dax, competitor: peer("BMW.DE", "BMW")),
            "ALV.DE": PeerChoice(index: dax, competitor: peer("MUV2.DE", "Munich Re")),
            "ADS.DE": PeerChoice(index: dax, competitor: peer("NKE", "Nike")),
            "TCS.NS": PeerChoice(index: nifty, competitor: peer("INFY.NS", "Infosys")),
            "INFY.NS": PeerChoice(index: nifty, competitor: peer("TCS.NS", "Tata Consultancy")),
            "HDFCBANK.NS": PeerChoice(index: nifty, competitor: peer("ICICIBANK.NS", "ICICI Bank"))
        ]
    }()

    static func suggest(for symbol: String) -> PeerChoice {
        if let choice = known[symbol] { return choice }
        if symbol.hasPrefix("^") {
            return PeerChoice(index: symbol == SavedInstrument.sp500.symbol ? nil : .sp500, competitor: nil)
        }
        // Otherwise the main index of the exchange the symbol trades on.
        let index: SavedInstrument
        if symbol.hasSuffix(".NS") || symbol.hasSuffix(".BO") {
            index = .nifty50
        } else if symbol.hasSuffix(".DE") {
            index = .dax
        } else if symbol.hasSuffix(".L") {
            index = .ftse100
        } else {
            index = .sp500
        }
        return PeerChoice(index: index, competitor: nil)
    }
}
