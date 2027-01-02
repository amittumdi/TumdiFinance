import Foundation
import Testing
@testable import TumdiFinance

@MainActor
struct LoanScheduleTests {
    private var fiveYearsAgo: Date { Calendar.current.date(byAdding: .year, value: -5, to: .now) ?? .now }

    private func loan(principal: Double, rate: Double, payment: Double, months: Int,
                      start: Date = .now, purpose: CreditPurpose = .standardCredit) -> LoanItem {
        LoanItem(name: "Test", purposeRaw: purpose.rawValue, principalEUR: principal,
                 annualInterestRate: rate, monthlyEMI_EUR: payment, startDate: start, durationMonths: months)
    }

    @Test("Schedule falls month by month and ends at zero")
    func scheduleReachesZero() {
        let schedule = loan(principal: 100_000, rate: 0.035, payment: 900, months: 180).amortizationSchedule
        let balances = schedule.map(\.remainingBalance)
        #expect(!balances.isEmpty)
        #expect(zip(balances, balances.dropFirst()).allSatisfy { $0 > $1 })
        #expect((balances.last ?? 1) < 0.02)
    }

    @Test("A paid-off loan no longer costs anything")
    func paidOffLoan() {
        let old = loan(principal: 5_000, rate: 0.04, payment: 300, months: 24, start: fiveYearsAgo)
        #expect(old.currentRemainingBalanceEUR == 0)
        #expect(old.activeMonthlyEMI_EUR == 0)
    }

    @Test("An underpaid loan keeps its balance after the term")
    func underpaidLoan() {
        let short = loan(principal: 10_000, rate: 0.05, payment: 100, months: 24, start: fiveYearsAgo)
        #expect(abs(short.currentRemainingBalanceEUR - 8_530.8) < 5)
        #expect(short.activeMonthlyEMI_EUR == 100)
    }

    @Test("Budget totals count mortgage interest and principal once")
    func mortgageTotals() {
        let mortgage = loan(principal: 200_000, rate: 0.03, payment: 1_000, months: 300, purpose: .houseCredit)
        let investments = CategoryDefinition(name: "Investments", symbolName: "chart.pie",
                                             colorHex: "#000000", isInvestmentCategory: true, sortOrder: 0)
        let saving = ExpenseItem(title: "ETF", categoryId: investments.id,
                                 categoryNameSnapshot: "Investments", monthlyAmountEUR: 300)
        let totals = BudgetTotals(incomes: [IncomeItem(title: "Salary", monthlyAmountEUR: 4_000)],
                                  expenses: [saving], categories: [investments], loans: [mortgage])
        #expect(abs(totals.outflowEUR - 1_300) < 0.01)
        #expect(abs(totals.investmentEUR - 800) < 0.01)
        #expect(abs(totals.plannedInvestmentsEUR - 300) < 0.01)
        #expect(abs(totals.netCashflowEUR - 2_700) < 0.01)
        #expect(abs(totals.investmentRatePct - 20) < 0.01)
    }
}

@MainActor
struct NumberInputTests {
    @Test("Reads German, English and Indian formats", arguments: [
        ("1.234,56", 1_234.56), ("1,234.56", 1_234.56), ("1.000", 1_000.0),
        ("1,00,000", 100_000.0), ("2500.5", 2_500.5), ("0,500", 0.5), ("€ 4.200", 4_200.0)
    ])
    func validInput(raw: String, expected: Double) {
        let parsed = AmountParser.parse(raw)
        #expect(parsed != nil)
        #expect(abs((parsed ?? -1) - expected) < 0.001)
    }

    @Test("Rejects text that is not an amount", arguments: ["", "abc", "12abc", "-5", "1,2.3,4"])
    func invalidInput(raw: String) {
        #expect(AmountParser.parse(raw) == nil)
    }
}

@MainActor
struct RetirementMathTests {
    private func corpus(need: Double, toRetire: Double, inRetirement: Double, post: Double, inflation: Double) -> Double {
        FinancialTotalsService.requiredCorpusAtRetirement(
            monthlyNeedTodayEUR: need, yearsToRetire: toRetire, yearsInRetirement: inRetirement,
            postReturnPct: post, inflationPct: inflation)
    }

    @Test("Corpus matches the reference spreadsheet")
    func referenceCorpus() {
        #expect(abs(corpus(need: 4_100, toRetire: 10, inRetirement: 48, post: 5, inflation: 3) - 2_092_231.80) < 1)
    }

    @Test("Equal return and inflation does not divide by zero")
    func equalRates() {
        #expect(abs(corpus(need: 1_000, toRetire: 0, inRetirement: 20, post: 3, inflation: 3) - 240_000) < 0.01)
    }

    @Test("Monthly saving closes the gap")
    func monthlySaving() {
        #expect(abs(FinancialTotalsService.requiredMonthlyContribution(gapEUR: 12_000, yearsToRetire: 1, preReturnPct: 0) - 1_000) < 0.01)
        #expect(FinancialTotalsService.requiredMonthlyContribution(gapEUR: -5, yearsToRetire: 10, preReturnPct: 6) == 0)
    }
}

@MainActor
struct HistoryAndCrashTests {
    private func bars(_ closes: [Double], daysApart: Double) -> [PriceBar] {
        closes.enumerated().map {
            PriceBar(date: Date(timeIntervalSince1970: Double($0.offset) * daysApart * 86_400), close: $0.element)
        }
    }

    @Test("Biggest fall and recovery are found")
    func drawdown() throws {
        let stats = try #require(HistoryStats.make(bars: bars([100, 120, 60, 90, 130], daysApart: 100), years: nil))
        #expect(abs(stats.worstFall.pct + 50) < 0.001)
        #expect(stats.worstFall.recovered != nil)
        #expect(abs(stats.totalReturnPct - 30) < 0.001)
    }

    @Test("A crash just before retirement cuts the value by its share in stocks")
    func crashBeforeRetirement() throws {
        let crash = try #require(CrashHistory.all.first { $0.id == "2007" })
        let impact = CrashHistory.impact(of: crash, timing: .atRetirement, sharesPct: 50, liquidEUR: 100_000,
                                         requiredCorpusEUR: 200_000, yearsToRetire: 0, preReturnPct: 6)
        #expect(abs(impact.valueAtRetirementEUR - 71_600) < 0.01)
    }

    @Test("Loan payoff without interest")
    func payoff() throws {
        let result = try #require(MoneyCheckup.payoff(balance: 1_200, annualRate: 0, payment: 100))
        #expect(result.months == 12)
        #expect(MoneyCheckup.payoff(balance: 10_000, annualRate: 0.12, payment: 50) == nil)
    }
}

@MainActor
struct ComparisonPeerTests {
    private func suggest(_ symbol: String, sector: String, industry: String, exchange: String = "NYQ") -> PeerSuggestion {
        let profile = CompanyProfile(symbol: symbol, name: symbol, type: "EQUITY", exchange: exchange,
                                     sector: sector, industry: industry)
        return PeerFinder.suggestion(symbol: symbol, profile: profile, related: [])
    }

    @Test("NVIDIA is compared with the semiconductor index and AMD")
    func nvidia() {
        let result = suggest("NVDA", sector: "Technology", industry: "Semiconductors", exchange: "NMS")
        #expect(result.indices.first?.symbol == "^SOX")
        #expect(result.competitors.first?.symbol == "AMD")
    }

    @Test("Novo Nordisk is compared with a health care index and Eli Lilly", arguments: ["NVO", "NOVO-B.CO"])
    func novo(symbol: String) {
        let result = suggest(symbol, sector: "Healthcare", industry: "Drug Manufacturers—General")
        #expect(result.indices.first?.symbol == "^SP500-35")
        #expect(result.competitors.first?.symbol == "LLY")
    }

    @Test("An unknown industry falls back to the listing index")
    func unknown() {
        let result = suggest("XYZ.DE", sector: "", industry: "")
        #expect(result.indices.map(\.symbol) == ["^GDAXI"])
    }

    @Test("Two listings of one company are not competitors")
    func sameCompany() {
        #expect(PeerFinder.isSameCompany("Novo Nordisk A/S", "Novo Nordisk"))
        #expect(!PeerFinder.isSameCompany("Tata Motors Limited", "Tata Consultancy Services"))
    }
}

@MainActor
struct SectorOutlookTests {
    private let zipped = "UEsDBBQAAAAIAOQOn12EhM6ZMgAAAEMAAAAFAAAAdC5jc3bLyy9J5eXi5dJx1HHi5TIyMDIxMDQw0lEw1DMw0FHQNQJScGFjmLABWJSXKze/CKgZAFBLAQIUAxQAAAAIAOQOn12EhM6ZMgAAAEMAAAAFAAAAAAAAAAAAAACAAQAAAAB0LmNzdlBLBQYAAAAAAQABADMAAABVAAAAAAA="

    @Test("A zipped daily file is unpacked, read and compounded by month")
    func frenchFile() throws {
        let data = try #require(Data(base64Encoded: zipped))
        let csv = String(data: try SectorDataLoader.unzipFirst(data), encoding: .isoLatin1) ?? ""
        let table = SectorDataLoader.parseFrenchDaily(csv)
        #expect(table.names == ["A", "B"])
        let month = try #require(SectorDataLoader.monthly(table.rows)[202401])
        #expect(abs(month[0] - 0.0201) < 0.00001)
        #expect(abs(month[1] + 0.02) < 0.00001)
    }

    @Test("Missing FRED values are skipped")
    func fredFile() {
        let values = SectorDataLoader.parseFred("observation_date,X\r\n2025-09-01,3.5\r\n2025-10-01,.\r\n")
        #expect(values == [202509: 3.5])
    }

    @Test("Months shift across year ends")
    func monthShift() {
        #expect(AnalogEngine.shift(202601, by: -1) == 202512)
        #expect(AnalogEngine.shift(202512, by: 13) == 202701)
    }

    @Test("A sector that always beats the market gives no signal, as that is its usual odds")
    func steadySector() throws {
        let months = (0..<600).map { AnalogEngine.shift(195001, by: $0) }
        let prices = Dictionary(uniqueKeysWithValues: (0..<620).map {
            (AnalogEngine.shift(194901, by: $0), 100 + Double($0) + Double($0 % 7))
        })
        let history = MarketHistory(
            months: months, sectorCodes: ["Hlth"],
            sectorReturns: months.indices.map { [0.011 + Double($0 % 5) * 0.001] },
            marketReturns: months.indices.map { 0.005 + Double($0 % 5) * 0.001 },
            riskFreeReturns: months.indices.map { 0.002 + Double($0 % 11) * 0.0001 },
            consumerPrices: prices, oilPrices: prices)
        let report = try #require(AnalogEngine(history: history).report())
        let sector = try #require(report.sectors.first)
        #expect(sector.beat == sector.cases)
        #expect(sector.lean == .unclear)
        #expect(report.buyRecord.total == 0)
    }
}

@MainActor
struct ScoreCardTests {
    @Test("Yearly figures are read once, taking the latest restatement and skipping quarters")
    func accounts() throws {
        let json = """
        {"entityName":"Test","facts":{"us-gaap":{
        "NetIncomeLoss":{"units":{"USD":[
        {"start":"2024-01-01","end":"2024-12-31","val":10,"form":"10-K","filed":"2025-02-01"},
        {"start":"2024-01-01","end":"2024-12-31","val":12,"form":"10-K","filed":"2026-02-01"},
        {"start":"2025-01-01","end":"2025-03-31","val":99,"form":"10-K","filed":"2026-02-01"},
        {"start":"2025-01-01","end":"2025-12-31","val":15,"form":"10-K","filed":"2026-02-01"}]}}}}}
        """
        let accounts = try #require(AccountsService.parse(Data(json.utf8)))
        #expect(accounts.netIncome.map(\.value) == [12, 15])
    }

    @Test("Earnings per share are restated for later splits only")
    func splits() {
        let eps = YearValue(end: "2023-12-31", value: 40, filed: "2024-02-01")
        let splits = [StockSplit(date: "2020-01-01", ratio: 2), StockSplit(date: "2024-06-10", ratio: 10)]
        #expect(ScoreCard.adjusted(eps, splits: splits) == 4)
    }
    @Test("Three scores are needed, and two points either way make a lean")
    func verdict() {
        func score(_ name: String, _ points: Int?) -> Score { Score(title: name, points: points, reasons: []) }
        #expect(ScoreCard.verdict([score("a", 1), score("b", 1), score("c", nil)]).0 == .unknown)
        #expect(ScoreCard.verdict([score("a", 1), score("b", 1), score("c", 0)]).0 == .buy)
    }

    @Test("A share rising faster than the market has a positive trend")
    func trend() {
        let months = (0..<48).map { AnalogEngine.shift(202001, by: $0) }
        let stock = months.enumerated().map { (month: $0.element, close: 100 * pow(1.02, Double($0.offset))) }
        let market = months.enumerated().map { (month: $0.element, close: 100 * pow(1.01, Double($0.offset))) }
        let result = ScoreCard.trend(stock: stock, market: market)
        #expect(result.score.points == 1)
        #expect(result.record?.beatPct == 100)
    }

    @Test("A risky or large holding counts against")
    func fit() {
        #expect(ScoreCard.fit(volatility: 40, marketVolatility: 16, worstFall: -60, sharePct: nil).points == -1)
        #expect(ScoreCard.fit(volatility: 16, marketVolatility: 16, worstFall: -20, sharePct: 25).points == -1)
        #expect(ScoreCard.fit(volatility: 16, marketVolatility: 16, worstFall: -20, sharePct: 5).points == 0)
    }
}

@MainActor
struct SectorModelTests {
    @Test("The equation solver finds a known answer")
    func solver() throws {
        let x = try #require(SectorModel.solve([[0, 2], [3, 1]], [4, 5]))
        #expect(abs(x[0] - 1) < 0.000001)
        #expect(abs(x[1] - 2) < 0.000001)
    }

    @Test("The model learns which sectors have always won")
    func learns() throws {
        let months = (0..<600).map { AnalogEngine.shift(195001, by: $0) }
        // Sectors 0, 1 and 2 earn more than the market every month; 3, 4 and 5 earn less.
        let returns = months.indices.map { i in
            (0..<6).map { s in (s < 3 ? 0.012 : 0.002) + Double((i + s) % 5) * 0.0005 }
        }
        let history = MarketHistory(
            months: months, sectorCodes: ["A", "B", "C", "D", "E", "F"], sectorReturns: returns,
            marketReturns: months.indices.map { 0.007 + Double($0 % 7) * 0.0005 },
            riskFreeReturns: months.indices.map { _ in 0.002 }, consumerPrices: [:], oilPrices: [:])
        let conditions: [[Double]?] = months.indices.map { i in
            i < 23 ? nil : [Double(i % 13) / 100, Double(i % 11) / 100, Double(i % 7) / 100,
                            Double(i % 5) / 100, Double(i % 17) / 100, Double(i % 19) / 100]
        }
        let model = try #require(SectorModel.run(history: history, conditions: conditions))
        #expect(Set(model.favoured) == ["A", "B", "C"])
        #expect(Set(model.avoided) == ["D", "E", "F"])
        #expect(model.record.favouredBeatPct == 100)
    }
}

@MainActor
struct RegionAndMoodTests {
    private func prices(from start: Int, months: Int, step: Double) -> [Int: Double] {
        Dictionary(uniqueKeysWithValues: (0..<months).map {
            (AnalogEngine.shift(start, by: $0), 100 * pow(1 + step, Double($0)))
        })
    }

    @Test("A young sector is left out instead of shortening everyone else's history")
    func assemble() throws {
        let market = prices(from: 200001, months: 300, step: 0.005)
        var sectors = (0..<6).map { (code: "S\($0)", prices: prices(from: 200101, months: 288, step: 0.006)) }
        sectors.append((code: "young", prices: prices(from: 202001, months: 60, step: 0.02)))
        let history = try #require(RegionData.assemble(
            market: market, sectors: sectors, before: 202701, rates: [:], inflation: [:], oil: [:]))
        #expect(history.sectorCodes.count == 6)
        #expect(history.months.first == 200102)
        #expect(history.sectorReturns.count == history.marketReturns.count)
    }

    @Test("A steadily rising gauge reads as very high")
    func mood() throws {
        let months = (0..<400).map { AnalogEngine.shift(198001, by: $0) }
        let history = MarketHistory(
            months: months, sectorCodes: [], sectorReturns: months.map { _ in [] },
            marketReturns: months.map { _ in 0.01 }, riskFreeReturns: months.map { _ in 0 },
            consumerPrices: [:], oilPrices: [:])
        let series = Dictionary(uniqueKeysWithValues: months.enumerated().map { ($0.element, Double($0.offset)) })
        let reading = try #require(MarketMood.read(
            MoodGauge(title: "t", meaning: "", series: series, delay: 0), history: history))
        #expect(reading.zone == .high)
        #expect(reading.afterUpPct == 100)
        #expect(abs(reading.usualPct - 12.6825) < 0.001)
    }

    @Test("Daily values are averaged by month")
    func average() {
        let values = MarketMood.monthlyAverage("date,VIX\n2026-01-02,10\n2026-01-05,20\n2026-01-06,.\n")
        #expect(values == [202601: 15])
    }
}

@MainActor
struct DataCacheTests {
    @Test("A stored value comes back until it is too old")
    func storeAndExpire() {
        let key = "test-\(UUID().uuidString)"
        DataCache.write([1, 2, 3], key: key, saved: Date().addingTimeInterval(-7_200))
        #expect(DataCache.read([Int].self, key: key, maxAge: DataCache.priceAge)?.value == [1, 2, 3])
        #expect(DataCache.read([Int].self, key: key, maxAge: 3_600)?.value == nil)
        DataCache.remove(key)
        #expect(DataCache.read([Int].self, key: key, maxAge: DataCache.priceAge)?.value == nil)
    }
}

@MainActor
struct ForecastLogTests {
    private func report(lean: Lean) -> OutlookReport {
        let sector = SectorOutlook(code: "Hlth", lean: lean, beat: 14, cases: 20, usualPct: 50,
                                   medianReturnPct: 8, lowReturnPct: -5, highReturnPct: 20)
        return OutlookReport(
            asOfMonth: 202610, marketYearPct: 0, swingPct: 0, ratePct: 0, rateChangePoints: 0, inflationPct: 0,
            oilChangePct: 0, similarMonths: [], sectors: [sector], buyRecord: TrackRecord(),
            sellRecord: TrackRecord(), firstTestYear: 1975, lastTestYear: 2025, model: nil)
    }

    private var january: Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: 2027, month: 1, day: 15)) ?? .now
    }

    @Test("The first record of a month is never overwritten")
    func frozen() {
        var book = ForecastBook()
        ForecastLog.add(report(lean: .buy), region: .usa, made: january, to: &book)
        ForecastLog.add(report(lean: .sell), region: .usa, made: january, to: &book)
        #expect(book.calls.count == 1)
        #expect(book.calls.first?.favoured == true)
        #expect(book.calls.first?.name == "Healthcare")
        #expect(book.calls.first?.month == 202701)
    }

    @Test("A call is measured only with finished months after it was made")
    func progress() throws {
        var book = ForecastBook()
        ForecastLog.add(report(lean: .buy), region: .usa, made: january, to: &book)
        let call = try #require(book.calls.first)
        let months = (0..<24).map { AnalogEngine.shift(202607, by: $0) }
        let history = MarketHistory(
            months: months, sectorCodes: ["Hlth"], sectorReturns: months.map { _ in [0.02] },
            marketReturns: months.map { _ in 0.01 }, riskFreeReturns: months.map { _ in 0 },
            consumerPrices: [:], oilPrices: [:])
        let may = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2027, month: 5, day: 3)) ?? .now
        let early = ForecastLog.progress(of: call, in: history, today: may)
        #expect(early.months == 3)
        #expect(abs((early.excessPct ?? 0) - (pow(1.02, 3) - pow(1.01, 3)) * 100) < 0.0001)
        let late = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2028, month: 6, day: 3)) ?? .now
        #expect(ForecastLog.progress(of: call, in: history, today: late).months == 12)
    }
}

@MainActor
struct RegionalDataTests {
    @Test("BIS files are read by their column names")
    func bis() {
        let csv = "FREQ,REF_AREA,TITLE,TIME_PERIOD,OBS_VALUE\r\nM,IN,\"Rates, India\",2026-09,5.25\r\n"
        #expect(RegionData.parseBIS(csv) == [202609: 5.25])
        let copy = "date,country_code,country,rate\n2026-09,IN,India,5.25\n2026-09,JP,Japan,1.25\n"
        #expect(RegionData.parseRateCopy(copy, code: "JP") == [202609: 1.25])
    }

    @Test("Countries are combined by averaging their monthly changes")
    func composite() {
        let first = [202601: 100.0, 202602: 110.0]
        let second = [202601: 50.0, 202602: 50.0]
        #expect(abs((RegionData.composite([first, second])[202602] ?? 0) - 105) < 0.0001)
        #expect(RegionData.averageLevels([[202601: 2], [202512: 4]])[202601] == 3)
    }

    @Test("Each region has its own countries and Japan is part of East Asia")
    func regions() {
        #expect(OutlookRegion.allCases.map { $0.rawValue } == ["USA", "Europe", "East Asia", "India"])
        #expect(OutlookRegion.eastAsia.countries.map { $0.code } == ["JP", "KR", "CN"])
        #expect(OutlookRegion.india.countries.map { $0.code } == ["IN"])
    }
}

@MainActor
struct BulkFileTests {
    @Test("A BIS column file is read by country, unit and month only")
    func columns() {
        let csv = """
        FREQ,Frequency,REF_AREA,UNIT_MEASURE,Series,2025,2026-09,2026-10,2026-10-01
        M,Monthly,IN,628,"Prices, India",240,250.5,252,
        D,Daily,IN,628,daily,,,,9
        M,Monthly,IN,771,yearly change,5,4,3,
        M,Monthly,ZZ,628,other,1,2,3,
        """
        let values = RegionData.parseBISColumns(Data(csv.utf8), areas: ["IN"], unit: "628")
        #expect(values == ["IN": [202609: 250.5, 202610: 252]])
    }

    @Test("Calls made with the wrong figures are kept but do not count")
    func correction() {
        let call = ForecastCall(month: 202701, made: .now, dataMonth: 202611, region: "India", method: .similar,
                                code: "^CNXIT", name: "IT", favoured: false, result: nil)
        let old = ForecastBook(recorded: ["202701|India|Similar times", "202701|USA|Similar times"], calls: [call])
        let book = old.corrected()
        #expect(book.calls.first?.region == "India (old)")
        #expect(book.calls.first?.note != nil)
        #expect(book.recorded == ["202701|USA|Similar times"])
        #expect(book.corrected().calls.first?.region == "India (old)")
    }
}

