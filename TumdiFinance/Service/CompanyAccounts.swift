import Foundation

/// One yearly figure. `filed` tells which stock splits the figure already reflects.
nonisolated struct YearValue: Sendable, Equatable {
    /// Last day of the period, as yyyy-MM-dd.
    let end: String
    let value: Double
    let filed: String
}

/// Yearly figures from a company's filings with the US SEC, oldest first.
nonisolated struct CompanyAccounts: Sendable {
    let name: String
    /// False for companies reporting under international rules (usually non-US listings).
    let isUSReport: Bool
    let revenue: [YearValue]
    let netIncome: [YearValue]
    let equity: [YearValue]
    let longTermDebt: [YearValue]
    let dilutedEPS: [YearValue]
    let epsInDollars: Bool
}

nonisolated enum AccountsError: LocalizedError {
    case notListed
    case unavailable

    var errorDescription: String? {
        switch self {
        case .notListed: return "No free company accounts exist for this symbol. The SEC only has companies that file in the US."
        case .unavailable: return "The SEC did not answer. Check your connection and the email address."
        }
    }
}

private nonisolated struct TickerEntry: Decodable {
    let cik_str: Int
    let ticker: String
}

private nonisolated struct FactsFile: Decodable {
    nonisolated struct Concept: Decodable { let units: [String: [Entry]]? }
    nonisolated struct Entry: Decodable {
        let start: String?
        let end: String
        let val: Double?
        let form: String?
        let filed: String?
    }
    let entityName: String?
    let facts: [String: [String: Concept]]
}

nonisolated enum AccountsService {
    /// The SEC asks every caller to name the app and give a contact email.
    private static func data(_ address: String, email: String) async throws -> Data {
        guard let url = URL(string: address) else { throw AccountsError.unavailable }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("MoneyPsychology \(email)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { throw AccountsError.unavailable }
        return data
    }

    @concurrent
    static func accounts(symbol: String, email: String) async throws -> CompanyAccounts {
        let listData = try await data("https://www.sec.gov/files/company_tickers.json", email: email)
        guard let list = try? JSONDecoder().decode([String: TickerEntry].self, from: listData),
              let entry = list.values.first(where: { $0.ticker == symbol })
        else { throw AccountsError.notListed }
        let number = String(format: "%010d", entry.cik_str)
        let raw = try await data("https://data.sec.gov/api/xbrl/companyfacts/CIK\(number).json", email: email)
        guard let accounts = parse(raw) else { throw AccountsError.notListed }
        return accounts
    }

    static func parse(_ raw: Data) -> CompanyAccounts? {
        guard let file = try? JSONDecoder().decode(FactsFile.self, from: raw) else { return nil }
        let isUS = file.facts["us-gaap"] != nil
        guard let facts = file.facts["us-gaap"] ?? file.facts["ifrs-full"] else { return nil }

        /// Companies change the label they use over the years, so several are merged by period.
        func yearly(_ labels: [String], flow: Bool, unit: ((String) -> Bool)) -> (values: [YearValue], unit: String) {
            var byEnd: [String: YearValue] = [:]
            var usedUnit = ""
            for label in labels {
                guard let units = facts[label]?.units else { continue }
                let matching = units.filter { unit($0.key) }
                guard let best = matching.max(by: { Self.newest($0.value) < Self.newest($1.value) }) else { continue }
                var found: [String: YearValue] = [:]
                for item in best.value {
                    guard let value = item.val, let filed = item.filed,
                          ["10-K", "10-K/A", "20-F", "20-F/A", "40-F"].contains(item.form ?? "") else { continue }
                    if flow {
                        // Only full years; quarters are left out.
                        guard let start = item.start, (340...390).contains(Self.days(from: start, to: item.end)) else { continue }
                    }
                    // A later filing restates earlier years, for example after a stock split.
                    if let old = found[item.end], old.filed >= filed { continue }
                    found[item.end] = YearValue(end: item.end, value: value, filed: filed)
                }
                if !found.isEmpty && usedUnit.isEmpty { usedUnit = best.key }
                if best.key == usedUnit {
                    byEnd.merge(found) { first, _ in first }
                }
            }
            return (byEnd.values.sorted { $0.end < $1.end }, usedUnit)
        }

        let money: (String) -> Bool = { !$0.contains("/") && $0 != "shares" && $0 != "pure" }
        let perShare: (String) -> Bool = { $0.hasSuffix("/shares") }

        let revenue = yearly(isUS
            ? ["RevenueFromContractWithCustomerExcludingAssessedTax", "Revenues", "SalesRevenueNet",
               "RevenueFromContractWithCustomerIncludingAssessedTax", "RevenuesNetOfInterestExpense"]
            : ["Revenue"], flow: true, unit: money).values
        let income = yearly(isUS ? ["NetIncomeLoss", "ProfitLoss"]
            : ["ProfitLossAttributableToOwnersOfParent", "ProfitLoss"], flow: true, unit: money).values
        let equity = yearly(isUS
            ? ["StockholdersEquity", "StockholdersEquityIncludingPortionAttributableToNoncontrollingInterest"]
            : ["EquityAttributableToOwnersOfParent", "Equity"], flow: false, unit: money).values
        let debt = yearly(isUS
            ? ["LongTermDebtNoncurrent", "LongTermDebt", "LongTermDebtAndCapitalLeaseObligations"]
            : ["LongtermBorrowings"], flow: false, unit: money).values
        let eps = yearly(isUS ? ["EarningsPerShareDiluted", "EarningsPerShareBasicAndDiluted"]
            : ["DilutedEarningsLossPerShare"], flow: true, unit: perShare)

        guard !income.isEmpty else { return nil }
        return CompanyAccounts(
            name: file.entityName ?? "", isUSReport: isUS, revenue: revenue, netIncome: income,
            equity: equity, longTermDebt: debt, dilutedEPS: eps.values, epsInDollars: eps.unit == "USD/shares")
    }

    private static func newest(_ items: [FactsFile.Entry]) -> String {
        items.map(\.end).max() ?? ""
    }

    /// Close enough to tell a full year from a quarter.
    static func days(from start: String, to end: String) -> Int {
        func number(_ text: String) -> Double {
            let p = text.split(separator: "-").compactMap { Double($0) }
            return p.count == 3 ? p[0] * 365.25 + p[1] * 30.44 + p[2] : 0
        }
        return Int((number(end) - number(start)).rounded())
    }
}
