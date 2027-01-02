import Foundation

/// US market history by month, oldest first.
nonisolated struct MarketHistory: Sendable {
    /// Consecutive months written as yyyymm.
    let months: [Int]
    let sectorCodes: [String]
    /// Returns as fractions: sectorReturns[month][sector].
    let sectorReturns: [[Double]]
    let marketReturns: [Double]
    let riskFreeReturns: [Double]
    let consumerPrices: [Int: Double]
    let oilPrices: [Int: Double]
    /// Each country's own figures; empty for the USA, whose figures are the conditions themselves.
    var local: [CountryFigure] = []
    /// Figures that could not be downloaded and are therefore ignored.
    var missing: [String] = []
}

nonisolated enum SectorDataError: LocalizedError {
    case download(String)
    case unreadable(String)
    case tooShort
    case timedOut
    case incomplete(Int, Int)

    var errorDescription: String? {
        switch self {
        case .download(let name): return "Could not download \(name). Check your connection and try again."
        case .unreadable(let name): return "The \(name) file has an unexpected format."
        case .tooShort: return "There is not enough history for this region yet."
        case .timedOut: return "The downloads took too long."
        case .incomplete(let loaded, let total): return "Only \(loaded) of \(total) price series could be used."
        }
    }
}

/// Downloads free long-history data and keeps it on the device for a day.
/// Sources: Kenneth R. French Data Library (Dartmouth) and FRED (Federal Reserve Bank of St. Louis).
nonisolated enum SectorDataLoader {
    private static let french = "https://mba.tuck.dartmouth.edu/pages/faculty/ken.french/ftp/"
    static let fred = "https://fred.stlouisfed.org/graph/fredgraph.csv?id="

    @concurrent
    static func load() async throws -> MarketHistory {
        async let industriesZip = file(french + "12_Industry_Portfolios_daily_CSV.zip", name: "sectors.zip")
        async let factorsZip = file(french + "F-F_Research_Data_Factors_daily_CSV.zip", name: "market.zip")
        async let priceFile = file(fred + "CPIAUCSL", name: "cpi.csv")
        async let oilFile = file(fred + "WTISPLC", name: "oil.csv")

        let industries = parseFrenchDaily(text(try unzipFirst(try await industriesZip)))
        let factors = parseFrenchDaily(text(try unzipFirst(try await factorsZip)))
        let prices = parseFred(text(try await priceFile))
        let oil = parseFred(text(try await oilFile))

        guard industries.names.count == 12, factors.names.count >= 4 else { throw SectorDataError.unreadable("sector") }
        guard !prices.isEmpty, !oil.isEmpty else { throw SectorDataError.unreadable("price") }

        // The factor columns are Mkt-RF, SMB, HML, RF, so the market is the first plus the last.
        let marketRows = factors.rows.map { (date: $0.date, values: [$0.values[0] + $0.values[3], $0.values[3]]) }
        let sectorMonths = monthly(industries.rows)
        let marketMonths = monthly(marketRows)
        let months = Set(sectorMonths.keys).intersection(marketMonths.keys).sorted()

        return MarketHistory(
            months: months, sectorCodes: industries.names,
            sectorReturns: months.map { sectorMonths[$0] ?? [] },
            marketReturns: months.map { marketMonths[$0]?[0] ?? 0 },
            riskFreeReturns: months.map { marketMonths[$0]?[1] ?? 0 },
            consumerPrices: prices, oilPrices: oil)
    }

    /// Downloaded files count as old from now on; they are still used if a new download fails.
    static func markStale() {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let perCountry = ["XM", "JP", "KR", "CN", "IN"].map { "bis-cpi-\($0).csv" } + ["bis-rate-col.zip", "bis-cpi-col.zip"]
        let perSeries = OutlookRegion.allCases.flatMap { $0.newsSeries }.map { "news-\($0).csv" }
        for name in perCountry + perSeries + ["sectors.zip", "market.zip", "cpi.csv", "oil.csv",
                                              "bis-rate-copy.csv", "mood.csv", "ebp.csv", "vix.csv"] {
            try? FileManager.default.setAttributes(
                [.modificationDate: Date.distantPast],
                ofItemAtPath: folder.appendingPathComponent("outlook-" + name).path)
        }
    }

    static func text(_ data: Data) -> String {
        String(data: data, encoding: .isoLatin1) ?? ""
    }

    static func file(_ address: String, name: String) async throws -> Data {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let local = folder.appendingPathComponent("outlook-" + name)
        let saved = try? Data(contentsOf: local)
        let changed = (try? FileManager.default.attributesOfItem(atPath: local.path))?[.modificationDate] as? Date
        if let saved, let changed, Date().timeIntervalSince(changed) < DataCache.researchAge { return saved }

        if let url = URL(string: address),
           let (data, response) = try? await URLSession.shared.data(for: request(url)),
           (response as? HTTPURLResponse)?.statusCode == 200 {
            try? data.write(to: local)
            return data
        }
        // An older copy is better than nothing.
        if let saved { return saved }
        throw SectorDataError.download(name)
    }

    private static func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 40)
        // The BIS turns away requests that do not look like they come from a browser.
        if url.host?.hasSuffix("bis.org") == true {
            request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        }
        return request
    }

    /// The first file inside a zip archive.
    static func unzipFirst(_ data: Data) throws -> Data {
        let bytes = [UInt8](data)
        func number(_ at: Int, _ length: Int) -> Int {
            (0..<length).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) }
        }
        let broken = SectorDataError.unreadable("zip")
        guard bytes.count > 22 else { throw broken }
        // The archive ends with a record that points to its table of contents.
        guard let end = stride(from: bytes.count - 22, through: 0, by: -1).first(where: { number($0, 4) == 0x06054b50 })
        else { throw broken }
        let entry = number(end + 16, 4)
        guard entry + 46 <= bytes.count, number(entry, 4) == 0x02014b50 else { throw broken }
        let method = number(entry + 10, 2)
        let size = number(entry + 20, 4)
        let header = number(entry + 42, 4)
        guard header + 30 <= bytes.count else { throw broken }
        let start = header + 30 + number(header + 26, 2) + number(header + 28, 2)
        guard start + size <= bytes.count else { throw broken }
        let body = Data(bytes[start..<start + size])
        if method == 0 { return body }
        guard method == 8 else { throw broken }
        return try (body as NSData).decompressed(using: .zlib) as Data
    }

    /// The first table of a French daily file: dates as yyyymmdd, returns in percent.
    static func parseFrenchDaily(_ csv: String) -> (names: [String], rows: [(date: Int, values: [Double])]) {
        var names: [String] = []
        var rows: [(date: Int, values: [Double])] = []
        for line in csv.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: ",", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            if names.isEmpty {
                if parts.count > 1 && parts[0].isEmpty && !parts[1].isEmpty { names = Array(parts.dropFirst()) }
                continue
            }
            if parts[0].count == 8, let date = Int(parts[0]) {
                let values = parts.dropFirst().compactMap { Double($0) }
                if values.count == names.count { rows.append((date, values)) }
            } else if !rows.isEmpty {
                break
            }
        }
        return (names, rows)
    }

    /// Daily percent returns compounded into monthly fractions.
    static func monthly(_ rows: [(date: Int, values: [Double])]) -> [Int: [Double]] {
        var growth: [Int: [Double]] = [:]
        for row in rows {
            let month = row.date / 100
            var total = growth[month] ?? Array(repeating: 1, count: row.values.count)
            for (i, value) in row.values.enumerated() {
                // -99.99 marks a missing value.
                if value > -99 { total[i] *= 1 + value / 100 }
            }
            growth[month] = total
        }
        return growth.mapValues { $0.map { $0 - 1 } }
    }

    static func parseFred(_ csv: String) -> [Int: Double] {
        var values: [Int: Double] = [:]
        for line in csv.split(whereSeparator: \.isNewline).dropFirst() {
            let parts = line.split(separator: ",")
            guard parts.count == 2, let value = Double(parts[1]) else { continue }
            let date = parts[0].split(separator: "-")
            if date.count == 3, let year = Int(date[0]), let month = Int(date[1]) {
                values[year * 100 + month] = value
            }
        }
        return values
    }
}
