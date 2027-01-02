import Foundation

/// A sector of a region. Where several countries offer a fund for it, their returns are averaged.
nonisolated struct RegionSector: Sendable {
    let code: String
    let name: String
    let symbols: [String]
}

nonisolated enum OutlookRegion: String, CaseIterable, Identifiable, Sendable {
    case usa = "USA"
    case europe = "Europe"
    case eastAsia = "East Asia"
    case india = "India"

    var id: String { rawValue }

    /// Countries whose interest rate and inflation describe the region, with their BIS codes.
    var countries: [(name: String, code: String)] {
        switch self {
        case .usa: return []
        case .europe: return [("Euro area", "XM")]
        case .eastAsia: return [("Japan", "JP"), ("South Korea", "KR"), ("China", "CN")]
        case .india: return [("India", "IN")]
        }
    }

    /// Funds or indices that stand for the whole market; several are averaged.
    var marketSymbols: [String] {
        switch self {
        case .usa: return ["^GSPC"]
        case .europe: return ["EXSA.DE"]
        case .eastAsia: return ["1306.T", "^KS11", "000001.SS"]
        case .india: return ["^NSEI"]
        }
    }

    /// News-based policy uncertainty series on FRED.
    var newsSeries: [String] {
        switch self {
        case .usa: return ["USEPUINDXM"]
        case .europe: return ["EUEPUINDXM"]
        case .eastAsia: return ["CHIEPUINDXM", "KOREAEPUINDXM"]
        case .india: return ["INDEPUINDXM"]
        }
    }

    var sectors: [RegionSector] {
        func one(_ symbol: String, _ name: String) -> RegionSector {
            RegionSector(code: symbol, name: name, symbols: [symbol])
        }
        func mix(_ code: String, _ name: String, _ symbols: [String]) -> RegionSector {
            RegionSector(code: code, name: name, symbols: symbols)
        }
        switch self {
        case .usa:
            return [one("NoDur", "Everyday goods"), one("Durbl", "Durable goods"), one("Manuf", "Manufacturing"),
                    one("Enrgy", "Energy"), one("Chems", "Chemicals"), one("BusEq", "Technology"),
                    one("Telcm", "Telecom"), one("Utils", "Utilities"), one("Shops", "Retail"),
                    one("Hlth", "Healthcare"), one("Money", "Finance"), one("Other", "Everything else")]
        case .europe:
            return [one("EXV1.DE", "Banks"), one("EXV2.DE", "Telecom"), one("EXV3.DE", "Technology"),
                    one("EXV4.DE", "Health care"), one("EXV5.DE", "Cars and parts"), one("EXV6.DE", "Basic resources"),
                    one("EXV7.DE", "Chemicals"), one("EXV8.DE", "Construction"), one("EXV9.DE", "Travel and leisure"),
                    one("EXH1.DE", "Oil and gas"), one("EXH2.DE", "Financial services"), one("EXH3.DE", "Food and drink"),
                    one("EXH4.DE", "Industrials"), one("EXH9.DE", "Utilities")]
        case .eastAsia:
            // Japan (.T), South Korea (.KS) and China (.SS, .SZ).
            return [mix("ea-tech", "Technology", ["1625.T", "1626.T", "091160.KS", "512480.SS"]),
                    mix("ea-banks", "Banks", ["1631.T", "091170.KS", "512800.SS"]),
                    mix("ea-finance", "Brokers and insurers", ["1632.T", "102970.KS", "512880.SS"]),
                    mix("ea-autos", "Cars", ["1622.T", "091180.KS"]),
                    mix("ea-health", "Health and pharma", ["1621.T", "512010.SS"]),
                    mix("ea-consumer", "Consumer", ["1617.T", "1630.T", "159928.SZ"]),
                    mix("ea-energy", "Energy and chemicals", ["1618.T", "1620.T", "117460.KS"]),
                    mix("ea-metals", "Steel and metals", ["1623.T", "117680.KS", "512400.SS"]),
                    mix("ea-build", "Construction and property", ["1619.T", "1633.T", "117700.KS"]),
                    mix("ea-machines", "Machinery and transport", ["1624.T", "1628.T", "102960.KS"]),
                    mix("ea-trade", "Wholesale trade", ["1629.T"]),
                    mix("ea-power", "Power and gas", ["1627.T"])]
        case .india:
            return [one("^NSEBANK", "Banks"), one("^CNXIT", "IT"), one("^CNXAUTO", "Autos"),
                    one("^CNXFMCG", "Consumer goods"), one("^CNXPHARMA", "Pharma"), one("^CNXENERGY", "Energy"),
                    one("^CNXMETAL", "Metals"), one("^CNXREALTY", "Real estate")]
        }
    }
}

/// A country's own interest rate and inflation, as shown on screen.
nonisolated struct CountryFigure: Codable, Sendable, Identifiable {
    var id: String { name }
    let name: String
    let ratePct: Double?
    /// yyyymm of the figures.
    let rateMonth: Int
    let inflationPct: Double?
    let inflationMonth: Int
}

/// Builds a region's history from Yahoo prices and each country's rates and inflation.
nonisolated enum RegionData {
    static let minimumYears = 14
    private static let query = "https://stats.bis.org/api/v2/data/dataflow/BIS/"
    private static let bulk = "https://data.bis.org/static/bulk/"
    /// A public copy of the BIS policy rates.
    private static let rateMirror =
        "https://raw.githubusercontent.com/datasets/central-bank-policy-rates/main/data/monthly.csv"

    /// `progress` names the step being worked on, so that a slow one can be seen.
    @concurrent
    static func load(_ region: OutlookRegion, progress: @escaping @Sendable (String) -> Void = { _ in })
        async throws -> MarketHistory {
        if region == .usa { return try await SectorDataLoader.load() }
        return try await withThrowingTaskGroup(of: MarketHistory.self, returning: MarketHistory.self) { group in
            group.addTask { try await build(region, progress: progress) }
            group.addTask {
                try await Task.sleep(nanoseconds: 150_000_000_000)
                throw SectorDataError.timedOut
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw SectorDataError.timedOut }
            return first
        }
    }

    @concurrent
    private static func build(_ region: OutlookRegion, progress: @escaping @Sendable (String) -> Void)
        async throws -> MarketHistory {
        let symbols = Array(Set(region.sectors.flatMap { $0.symbols } + region.marketSymbols)).sorted()
        var prices: [String: [Int: Double]] = [:]
        // A few at a time: Yahoo slows down or refuses a flood of requests.
        for start in stride(from: 0, to: symbols.count, by: 6) {
            progress("Prices \(start) of \(symbols.count)")
            let batch = symbols[start..<min(start + 6, symbols.count)]
            await withTaskGroup(of: (String, [Int: Double]).self) { group in
                for symbol in batch {
                    group.addTask { (symbol, await HistoryService.monthly(symbol: symbol)) }
                }
                for await (symbol, series) in group { prices[symbol] = series }
            }
            try Task.checkCancellation()
        }

        var missing: [String] = []
        progress("Interest rates")
        let rates = await policyRates(region.countries.map { $0.code })
        progress("Inflation")
        let priceIndices = await consumerPrices(region.countries.map { $0.code })
        var figures: [CountryFigure] = []
        for country in region.countries {
            if rates[country.code] == nil { missing.append("\(country.name) interest rate") }
            if priceIndices[country.code] == nil { missing.append("\(country.name) inflation") }
            figures.append(figure(country.name, rate: rates[country.code] ?? [:], prices: priceIndices[country.code] ?? [:]))
        }
        progress("Oil price")
        let oil = SectorDataLoader.parseFred(SectorDataLoader.text(
            try await SectorDataLoader.file(SectorDataLoader.fred + "WTISPLC", name: "oil.csv")))

        progress("Working out the history")
        let today = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: Date())
        let thisMonth = (today.year ?? 0) * 100 + (today.month ?? 0)
        guard var history = assemble(
            market: composite(region.marketSymbols.map { prices[$0] ?? [:] }),
            sectors: region.sectors.map { sector in
                (code: sector.code, prices: composite(sector.symbols.map { prices[$0] ?? [:] }))
            },
            before: thisMonth,
            rates: averageLevels(region.countries.compactMap { rates[$0.code] }),
            inflation: composite(region.countries.compactMap { priceIndices[$0.code] }), oil: oil)
        else {
            throw SectorDataError.incomplete(prices.values.filter { !$0.isEmpty }.count, symbols.count)
        }
        history.local = figures
        history.missing = missing
        return history
    }

    // MARK: Country data

    /// The public copy first; the BIS download file if that fails.
    private static func policyRates(_ codes: [String]) async -> [String: [Int: Double]] {
        var result: [String: [Int: Double]] = [:]
        if let copy = try? await SectorDataLoader.file(rateMirror, name: "bis-rate-copy.csv") {
            let text = SectorDataLoader.text(copy)
            for code in codes {
                let values = parseRateCopy(text, code: code)
                if !values.isEmpty { result[code] = values }
            }
        }
        if result.count < codes.count,
           let zip = try? await SectorDataLoader.file(bulk + "WS_CBPOL_csv_col.zip", name: "bis-rate-col.zip"),
           let csv = try? SectorDataLoader.unzipFirst(zip) {
            result.merge(parseBISColumns(csv, areas: Set(codes), unit: nil)) { first, _ in first }
        }
        return result
    }

    /// Consumer price index (2010 = 100) from the BIS long series. The BIS download file first, because
    /// its query service has been out of order; that service is tried for whatever is left.
    private static func consumerPrices(_ codes: [String]) async -> [String: [Int: Double]] {
        var result: [String: [Int: Double]] = [:]
        if let zip = try? await SectorDataLoader.file(bulk + "WS_LONG_CPI_csv_col.zip", name: "bis-cpi-col.zip"),
           let csv = try? SectorDataLoader.unzipFirst(zip) {
            result = parseBISColumns(csv, areas: Set(codes), unit: "628")
        }
        for code in codes where result[code] == nil {
            let address = query + "WS_LONG_CPI/1.0/M.\(code).628?format=csv"
            if let data = try? await SectorDataLoader.file(address, name: "bis-cpi-\(code).csv") {
                let values = parseBIS(SectorDataLoader.text(data))
                if !values.isEmpty { result[code] = values }
            }
        }
        return result
    }

    /// A BIS "column" file: one row per series with its attributes, then one column per period.
    /// Returns the monthly values of the wanted countries.
    static func parseBISColumns(_ data: Data, areas: Set<String>, unit: String?) -> [String: [Int: Double]] {
        var result: [String: [Int: Double]] = [:]
        var header = true
        var frequencyAt = 0, areaAt = 0
        var unitAt: Int?
        var periods: [(column: Int, month: Int)] = []

        var fields: [String] = []
        var current: [UInt8] = []
        var quoted = false
        // Daily series are by far the longest rows and are not needed.
        var skipping = false

        func code(_ text: String) -> String { String(text.prefix { $0 != ":" }) }

        func endField() {
            fields.append(String(decoding: current, as: UTF8.self))
            current.removeAll(keepingCapacity: true)
            if !header && fields.count == frequencyAt + 1 && code(fields[frequencyAt]) != "M" { skipping = true }
        }

        func endRow() {
            defer {
                fields.removeAll(keepingCapacity: true)
                current.removeAll(keepingCapacity: true)
                skipping = false
            }
            guard !skipping else { return }
            endField()
            if header {
                guard fields.count > 1 else { return }
                let names = fields.map { $0.replacingOccurrences(of: "\u{FEFF}", with: "") }
                frequencyAt = names.firstIndex { code($0) == "FREQ" } ?? 0
                areaAt = names.firstIndex { code($0) == "REF_AREA" } ?? 0
                unitAt = names.firstIndex { code($0) == "UNIT_MEASURE" }
                for (i, name) in names.enumerated() where name.count == 7 {
                    if let month = Self.monthKey(name) { periods.append((column: i, month: month)) }
                }
                header = false
                return
            }
            guard !skipping, fields.count > max(areaAt, frequencyAt) else { return }
            let area = code(fields[areaAt])
            guard areas.contains(area) else { return }
            if let unit, let unitAt, unitAt < fields.count, code(fields[unitAt]) != unit { return }
            for period in periods where period.column < fields.count {
                if let value = Double(fields[period.column]), value.isFinite {
                    result[area, default: [:]][period.month] = value
                }
            }
        }

        for byte in data {
            if byte == UInt8(ascii: "\"") {
                quoted.toggle()
            } else if !quoted && byte == UInt8(ascii: ",") {
                if !skipping { endField() }
            } else if !quoted && byte == UInt8(ascii: "\n") {
                endRow()
            } else if byte != UInt8(ascii: "\r") && !skipping {
                current.append(byte)
            }
        }
        if !fields.isEmpty || !current.isEmpty { endRow() }
        return result
    }

    /// Reads the TIME_PERIOD and OBS_VALUE columns of a BIS download.
    static func parseBIS(_ csv: String) -> [Int: Double] {
        func fields(_ line: Substring) -> [String] {
            var result: [String] = []
            var current = ""
            var quoted = false
            for character in line {
                if character == "\"" {
                    quoted.toggle()
                } else if character == "," && !quoted {
                    result.append(current)
                    current = ""
                } else {
                    current.append(character)
                }
            }
            result.append(current)
            return result
        }
        let lines = csv.split(whereSeparator: \.isNewline)
        guard let head = lines.first else { return [:] }
        let names = fields(head).map { String($0.split(separator: ":").first ?? "") }
        guard let time = names.firstIndex(of: "TIME_PERIOD"), let value = names.firstIndex(of: "OBS_VALUE") else { return [:] }
        var values: [Int: Double] = [:]
        for line in lines.dropFirst() {
            let row = fields(line)
            guard row.count > max(time, value), let number = Double(row[value]), number.isFinite else { continue }
            if let key = monthKey(row[time]) { values[key] = number }
        }
        return values
    }

    /// The copy has the columns date, country_code, country, rate.
    static func parseRateCopy(_ csv: String, code: String) -> [Int: Double] {
        var values: [Int: Double] = [:]
        for line in csv.split(whereSeparator: \.isNewline).dropFirst() {
            let parts = line.split(separator: ",")
            guard parts.count >= 4, parts[1] == code[...], let rate = Double(parts[parts.count - 1]),
                  let key = monthKey(String(parts[0])) else { continue }
            values[key] = rate
        }
        return values
    }

    private static func monthKey(_ text: String) -> Int? {
        let parts = text.split(separator: "-")
        guard parts.count >= 2, let year = Int(parts[0]), let month = Int(parts[1]) else { return nil }
        return year * 100 + month
    }

    private static func figure(_ name: String, rate: [Int: Double], prices: [Int: Double]) -> CountryFigure {
        let rateMonth = rate.keys.max() ?? 0
        let priceMonth = prices.keys.max() ?? 0
        var inflation: Double?
        if let now = prices[priceMonth], let before = prices[AnalogEngine.shift(priceMonth, by: -12)], before > 0 {
            inflation = (now / before - 1) * 100
        }
        return CountryFigure(name: name, ratePct: rate[rateMonth], rateMonth: rateMonth,
                             inflationPct: inflation, inflationMonth: priceMonth)
    }

    // MARK: Combining

    /// One index out of several price series: the average of their monthly changes.
    static func composite(_ series: [[Int: Double]]) -> [Int: Double] {
        let all = series.filter { !$0.isEmpty }
        if all.count <= 1 { return all.first ?? [:] }
        guard var month = all.compactMap({ $0.keys.min() }).min(),
              let last = all.compactMap({ $0.keys.max() }).max() else { return [:] }
        var level = 100.0
        var result = [month: level]
        while month < last {
            let next = AnalogEngine.shift(month, by: 1)
            let changes = all.compactMap { one -> Double? in
                guard let before = one[month], let after = one[next], before > 0 else { return nil }
                let change = after / before - 1
                // A jump this large is a data fault, not a market move.
                return abs(change) > 0.6 ? nil : change
            }
            if !changes.isEmpty { level *= 1 + changes.reduce(0, +) / Double(changes.count) }
            result[next] = level
            month = next
        }
        return result
    }

    /// Average of several rates each month; a country that has not reported keeps its last value.
    static func averageLevels(_ series: [[Int: Double]]) -> [Int: Double] {
        let months = Set(series.flatMap { $0.keys })
        var result: [Int: Double] = [:]
        for month in months {
            let values = series.compactMap { one -> Double? in
                for back in 0...6 {
                    if let value = one[AnalogEngine.shift(month, by: -back)] { return value }
                }
                return nil
            }
            if !values.isEmpty { result[month] = values.reduce(0, +) / Double(values.count) }
        }
        return result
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
