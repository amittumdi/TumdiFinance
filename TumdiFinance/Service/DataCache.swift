import Foundation

/// Keeps downloaded and calculated data on the device, so screens open at once.
nonisolated enum DataCache {
    /// Market prices are fetched again after this long.
    static let priceAge: TimeInterval = 3 * 3600
    /// Monthly research data and the results worked out from it.
    static let researchAge: TimeInterval = 24 * 3600

    private nonisolated struct Box<Value: Codable>: Codable {
        let saved: Date
        let value: Value
    }

    private static var folder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("market-cache", isDirectory: true)
    }

    private static func file(_ key: String) -> URL {
        folder.appendingPathComponent(key.replacingOccurrences(of: "/", with: "-") + ".plist")
    }

    /// The stored value and when it was saved, if it is not older than `maxAge`.
    static func read<Value: Codable>(_ type: Value.Type, key: String, maxAge: TimeInterval) -> (value: Value, saved: Date)? {
        guard let data = try? Data(contentsOf: file(key)),
              let box = try? PropertyListDecoder().decode(Box<Value>.self, from: data),
              Date().timeIntervalSince(box.saved) < maxAge else { return nil }
        return (box.value, box.saved)
    }

    static func write<Value: Codable>(_ value: Value, key: String, saved: Date = Date()) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        if let data = try? encoder.encode(Box(saved: saved, value: value)) {
            try? data.write(to: file(key))
        }
    }

    /// Makes a value count as old, but keeps it in case there is no connection.
    static func expire<Value: Codable>(_ type: Value.Type, key: String) {
        if let item = read(type, key: key, maxAge: .infinity) {
            write(item.value, key: key, saved: min(item.saved, Date().addingTimeInterval(-researchAge - 60)))
        }
    }

    static func remove(_ key: String) {
        try? FileManager.default.removeItem(at: file(key))
    }
}

/// A finished sector outlook for one region.
nonisolated struct OutlookPage: Codable, Sendable {
    let report: OutlookReport
    var mood: [MoodReading]

    /// An outlook with figures missing is kept only as long as prices, so that it is retried soon.
    static func stamp(_ report: OutlookReport, made: Date = Date()) -> Date {
        report.missing.isEmpty ? made : made.addingTimeInterval(DataCache.priceAge - DataCache.researchAge)
    }

    /// Change the number when the calculation changes, so that old results are not shown.
    static func key(_ region: OutlookRegion) -> String { "outlook-v65-\(region.rawValue)" }
}
