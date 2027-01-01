import Foundation

nonisolated enum OutlookRegion: String, CaseIterable, Identifiable, Sendable {
    case usa = "USA"
    case europe = "Europe"
    case japan = "Japan"
    case india = "India"

    var id: String { rawValue }

    /// The fund or index that stands for the whole market of the region.
    var marketSymbol: String {
        switch self {
        case .usa: return "^GSPC"
        case .europe: return "EXSA.DE"
        case .japan: return "1306.T"
        case .india: return "^NSEI"
        }
    }

    /// Sector funds or indices as Yahoo names them, and what to call them on screen.
    var sectors: [(symbol: String, name: String)] {
        switch self {
        case .usa:
            return [("NoDur", "Everyday goods"), ("Durbl", "Durable goods"), ("Manuf", "Manufacturing"),
                    ("Enrgy", "Energy"), ("Chems", "Chemicals"), ("BusEq", "Technology"), ("Telcm", "Telecom"),
                    ("Utils", "Utilities"), ("Shops", "Retail"), ("Hlth", "Healthcare"), ("Money", "Finance"),
                    ("Other", "Everything else")]
        case .europe:
            return [("EXV1.DE", "Banks"), ("EXV2.DE", "Telecom"), ("EXV3.DE", "Technology"),
                    ("EXV4.DE", "Health care"), ("EXV5.DE", "Cars and parts"), ("EXV6.DE", "Basic resources"),
                    ("EXV7.DE", "Chemicals"), ("EXV8.DE", "Construction"), ("EXV9.DE", "Travel and leisure"),
                    ("EXH1.DE", "Oil and gas"), ("EXH2.DE", "Financial services"), ("EXH3.DE", "Food and drink"),
                    ("EXH4.DE", "Industrials"), ("EXH9.DE", "Utilities")]
        case .japan:
            return [("1617.T", "Foods"), ("1618.T", "Energy"), ("1619.T", "Construction"),
                    ("1620.T", "Materials and chemicals"), ("1621.T", "Pharma"), ("1622.T", "Cars and transport gear"),
                    ("1623.T", "Steel and metals"), ("1624.T", "Machinery"), ("1625.T", "Electricals and precision"),
                    ("1626.T", "IT and services"), ("1627.T", "Power and gas"), ("1628.T", "Transport and logistics"),
                    ("1629.T", "Wholesale trade"), ("1630.T", "Retail"), ("1631.T", "Banks"),
                    ("1632.T", "Finance without banks"), ("1633.T", "Real estate")]
        case .india:
            return [("^NSEBANK", "Banks"), ("^CNXIT", "IT"), ("^CNXAUTO", "Autos"), ("^CNXFMCG", "Consumer goods"),
                    ("^CNXPHARMA", "Pharma"), ("^CNXENERGY", "Energy"), ("^CNXMETAL", "Metals"),
                    ("^CNXREALTY", "Real estate")]
        }
    }
}

/// Builds a region's history from Yahoo prices. Rates, inflation and oil are the US series,
/// which set the tone for world markets; market trend and swings are the region's own.
nonisolated enum RegionData {
    static let minimumYears = 14

    @concurrent
    static func load(_ region: OutlookRegion) async throws -> MarketHistory {
        if region == .usa { return try await SectorDataLoader.load() }

        let symbols = region.sectors.map { $0.symbol } + [region.marketSymbol]
        let prices = await withTaskGroup(of: (String, [Int: Double]).self, returning: [String: [Int: Double]].self) { group in
            for symbol in symbols {
                group.addTask { (symbol, await monthEnds(symbol)) }
            }
            var all: [String: [Int: Double]] = [:]
            for await (symbol, series) in group { all[symbol] = series }
            return all
        }

        let rates = SectorDataLoader.parseFred(SectorDataLoader.text(
            try await SectorDataLoader.file(SectorDataLoader.fred + "TB3MS", name: "tb3.csv")))
        let inflation = SectorDataLoader.parseFred(SectorDataLoader.text(
            try await SectorDataLoader.file(SectorDataLoader.fred + "CPIAUCSL", name: "cpi.csv")))
        let oil = SectorDataLoader.parseFred(SectorDataLoader.text(
            try await SectorDataLoader.file(SectorDataLoader.fred + "WTISPLC", name: "oil.csv")))

        let today = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: Date())
        let thisMonth = (today.year ?? 0) * 100 + (today.month ?? 0)
        guard let history = assemble(
            market: prices[region.marketSymbol] ?? [:],
            sectors: region.sectors.map { (code: $0.symbol, prices: prices[$0.symbol] ?? [:]) },
            before: thisMonth, rates: rates, inflation: inflation, oil: oil)
        else { throw SectorDataError.tooShort }
        return history
    }

    /// Month-end closes, kept on the device for a week.
    private static func monthEnds(_ symbol: String) async -> [Int: Double] {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let file = folder.appendingPathComponent("months-\(symbol).json")
        let saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Int: Double].self, from: $0) }
        let changed = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
        if let saved, let changed, Date().timeIntervalSince(changed) < 7 * 86_400 { return saved }

        guard let history = try? await HistoryService.history(symbol: symbol), history.isDaily else { return saved ?? [:] }
        let months = Dictionary(ScoreCard.monthEnds(history.bars).map { ($0.month, $0.close) },
                                uniquingKeysWith: { _, last in last })
        try? JSONEncoder().encode(months).write(to: file)
        return months
    }

    /// Lines the series up month by month. Sectors that are too young or look broken are left out.
    static func assemble(
        market: [Int: Double], sectors: [(code: String, prices: [Int: Double])], before thisMonth: Int,
        rates: [Int: Double], inflation: [Int: Double], oil: [Int: Double]
    ) -> MarketHistory? {
        guard let marketStart = market.keys.min(), let end = market.keys.filter({ $0 < thisMonth }).max() else { return nil }
        let latestStart = AnalogEngine.shift(end, by: -12 * minimumYears)

        /// Monthly returns from `start` to `end`; nil if the series has holes or impossible jumps.
        func returns(_ prices: [Int: Double], from start: Int) -> [Double]? {
            var result: [Double] = []
            var month = start
            guard var last = prices[start] else { return nil }
            var missing = 0
            while month < end {
                month = AnalogEngine.shift(month, by: 1)
                let price = prices[month] ?? last
                missing = prices[month] == nil ? missing + 1 : 0
                let change = price / last - 1
                if missing > 2 || abs(change) > 0.6 { return nil }
                result.append(change)
                last = price
            }
            return result
        }

        let usable = sectors.filter { ($0.prices.keys.min() ?? Int.max) <= latestStart }
        guard usable.count >= 6, marketStart <= latestStart else { return nil }
        let start = max(marketStart, usable.compactMap { $0.prices.keys.min() }.max() ?? marketStart)
        guard let marketReturns = returns(market, from: start) else { return nil }
        let columns = usable.compactMap { sector in
            returns(sector.prices, from: start).map { (code: sector.code, values: $0) }
        }
        guard columns.count >= 6 else { return nil }

        var months: [Int] = []
        var month = start
        while month < end {
            month = AnalogEngine.shift(month, by: 1)
            months.append(month)
        }
        var rate = rates[start] ?? 0
        let riskFree = months.map { item -> Double in
            rate = rates[item] ?? rate
            return rate / 1200
        }
        return MarketHistory(
            months: months, sectorCodes: columns.map { $0.code },
            sectorReturns: months.indices.map { i in columns.map { $0.values[i] } },
            marketReturns: marketReturns, riskFreeReturns: riskFree,
            consumerPrices: inflation, oilPrices: oil)
    }
}
