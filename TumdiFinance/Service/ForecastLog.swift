import Foundation

/// One call as it was made. It is never edited afterwards; only its result is added.
nonisolated struct ForecastCall: Codable, Identifiable, Sendable {
    nonisolated enum Method: String, Codable, Sendable {
        case similar = "Similar times"
        case model = "Learning model"
    }

    var id: String { "\(month)|\(region)|\(method.rawValue)|\(code)" }
    /// The calendar month (yyyymm) in which the call was made.
    let month: Int
    let made: Date
    /// The newest month of data the call was based on.
    let dataMonth: Int
    var region: String
    let method: Method
    let code: String
    let name: String
    /// True if the sector was expected to beat its market, false if expected to lag.
    let favoured: Bool
    /// Percentage points against the market over the 12 months after `month`.
    var result: Double?
    /// Set when a call must not count, with the reason.
    var note: String?

    var right: Bool? { result.map { favoured ? $0 > 0 : $0 <= 0 } }
}

nonisolated struct ForecastBook: Codable, Sendable {
    /// Month, region and method already written down, even if there was nothing to call.
    var recorded: Set<String> = []
    var calls: [ForecastCall] = []
    var format: Int?

    /// Calls for other regions made before version 2 used US rates and inflation by mistake.
    /// They stay visible, are not counted, and the month can be recorded again.
    func corrected() -> ForecastBook {
        guard (format ?? 1) < 2 else { return self }
        var book = self
        for i in book.calls.indices where book.calls[i].region != "USA" {
            book.calls[i].region += " (old)"
            book.calls[i].note = "Made with US figures by mistake. Not counted."
        }
        book.recorded = recorded.filter { $0.split(separator: "|").dropFirst().first == "USA" }
        book.format = 2
        return book
    }
}

nonisolated enum ForecastLog {
    static let horizon = 12

    static func month(of date: Date) -> Int {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
        return (parts.year ?? 0) * 100 + (parts.month ?? 0)
    }

    /// Adds this month's calls. The first record of a month stands; later ones are ignored.
    static func add(_ report: OutlookReport, region: OutlookRegion, made: Date, to book: inout ForecastBook) {
        // A call made with figures missing would not be a fair test.
        guard report.missing.isEmpty else { return }
        let month = Self.month(of: made)
        func name(_ code: String) -> String { region.sectors.first { $0.code == code }?.name ?? code }

        func write(_ method: ForecastCall.Method, _ picks: [(code: String, favoured: Bool)]) {
            let key = "\(month)|\(region.rawValue)|\(method.rawValue)"
            guard !book.recorded.contains(key) else { return }
            book.recorded.insert(key)
            book.calls += picks.map {
                ForecastCall(month: month, made: made, dataMonth: report.asOfMonth, region: region.rawValue,
                             method: method, code: $0.code, name: name($0.code), favoured: $0.favoured, result: nil)
            }
        }

        write(.similar, report.sectors.filter { $0.lean != .unclear }.map { (code: $0.code, favoured: $0.lean == .buy) })
        if let model = report.model {
            let favoured = model.favoured.map { (code: $0, favoured: true) }
            let avoided = model.avoided.map { (code: $0, favoured: false) }
            write(.model, favoured + avoided)
        }
    }

    /// How the sector has done against its market since the month after the call.
    static func progress(of call: ForecastCall, in history: MarketHistory, today: Date = Date())
        -> (months: Int, excessPct: Double?) {
        guard let sector = history.sectorCodes.firstIndex(of: call.code) else { return (0, nil) }
        let thisMonth = month(of: today)
        var own = 1.0, market = 1.0
        var months = 0
        var next = AnalogEngine.shift(call.month, by: 1)
        // Only finished months count.
        while months < horizon, next < thisMonth, let i = history.months.firstIndex(of: next) {
            own *= 1 + history.sectorReturns[i][sector]
            market *= 1 + history.marketReturns[i]
            months += 1
            next = AnalogEngine.shift(next, by: 1)
        }
        return (months, months > 0 ? (own - market) * 100 : nil)
    }

    // MARK: Storage

    /// Application Support, unlike Caches, is never emptied by iOS and is part of backups.
    private static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("forecast-log.json")
    }

    /// Nil if a log exists but cannot be read, so that it is not overwritten.
    static func read() -> ForecastBook? {
        guard FileManager.default.fileExists(atPath: file.path) else { return ForecastBook().corrected() }
        guard let data = try? Data(contentsOf: file) else { return nil }
        return (try? JSONDecoder().decode(ForecastBook.self, from: data))?.corrected()
    }

    static func save(_ book: ForecastBook) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(book) {
            try? data.write(to: file, options: .atomic)
        }
    }

    static func record(_ report: OutlookReport, region: OutlookRegion, made: Date) {
        guard var book = read() else { return }
        add(report, region: region, made: made, to: &book)
        save(book)
    }

    /// The stored outlook of a region, or a new one, written into the log.
    @concurrent
    static func outlook(for region: OutlookRegion) async throws -> (report: OutlookReport, made: Date) {
        let key = OutlookPage.key(region)
        if let stored = DataCache.read(OutlookPage.self, key: key, maxAge: DataCache.researchAge) {
            return (stored.value.report, stored.saved)
        }
        let report = try AnalogEngine.report(for: try await RegionData.load(region))
        let made = Date()
        DataCache.write(OutlookPage(report: report, mood: []), key: key, saved: OutlookPage.stamp(report, made: made))
        return (report, made)
    }
}
