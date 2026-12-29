import SwiftUI
import Charts

/// Facts from past daily prices for one instrument, next to the S&P 500.
struct HistoryAnalysisView: View {
    let watchlist: [String]

    private enum Period: String, CaseIterable, Identifiable {
        case one = "1Y", three = "3Y", five = "5Y", ten = "10Y", twenty = "20Y", all = "All"
        var id: String { rawValue }
        var years: Int? {
            switch self {
            case .one: return 1
            case .three: return 3
            case .five: return 5
            case .ten: return 10
            case .twenty: return 20
            case .all: return nil
            }
        }
    }

    private static let benchmarkSymbol = "^GSPC"

    @State private var symbol = "^GSPC"
    @State private var period: Period = .ten
    @State private var query = ""
    @State private var matches: [SymbolMatch] = []
    @State private var history: PriceHistory?
    @State private var benchmark: PriceHistory?
    @State private var message: String?
    @State private var isLoading = false
    @State private var attempt = 0

    private var stats: HistoryStats? {
        history.flatMap { HistoryStats.make(bars: $0.bars, years: period.years) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                searchCard
                Picker("Period", selection: $period) {
                    ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if isLoading {
                    ProgressView("Loading daily prices…").padding(.top, 24)
                } else if let message {
                    VStack(spacing: 10) {
                        Text(message).font(.footnote).multilineTextAlignment(.center)
                        Button("Try again") { attempt += 1 }.buttonStyle(PrimaryButtonStyle())
                    }
                    .card()
                } else if let history, let stats {
                    summaryCard(history, stats)
                    comparisonCard(history, stats)
                    holdingCard(stats)
                    yearsCard(stats)
                    Text("Calculated from Yahoo Finance daily closes. Price indices leave out dividends. Past results do not predict future results, and this is not investment advice.")
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
        }
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
        .navigationTitle("History Analysis")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(symbol) \(attempt)") { await load() }
        .task(id: query) { await search() }
    }

    // MARK: Loading

    private func load() async {
        isLoading = true
        message = nil
        history = nil
        do {
            let loaded = try await HistoryService.history(symbol: symbol)
            if Task.isCancelled { return }
            history = loaded
            if symbol == Self.benchmarkSymbol {
                benchmark = loaded
            } else if benchmark == nil {
                benchmark = try? await HistoryService.history(symbol: Self.benchmarkSymbol)
            }
        } catch {
            if Task.isCancelled { return }
            message = error.localizedDescription
        }
        isLoading = false
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else {
            matches = []
            return
        }
        try? await Task.sleep(nanoseconds: 350_000_000)
        if Task.isCancelled { return }
        matches = (try? await HistoryService.search(text)) ?? []
    }

    private func choose(_ newSymbol: String) {
        symbol = newSymbol
        query = ""
        matches = []
    }

    // MARK: Cards

    private var searchCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Search a share, ETF or index", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .frame(minHeight: 36)
            ForEach(matches) { match in
                Divider()
                Button { choose(match.symbol) } label: {
                    ValueRow(title: match.name, subtitle: "\(match.symbol) · \(match.exchange)", value: "")
                }
                .buttonStyle(.plain)
            }
            if matches.isEmpty && !watchlist.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(watchlist, id: \.self) { item in
                            Button(item) { choose(item) }
                                .font(.caption.weight(.semibold))
                                .buttonStyle(.bordered)
                                .tint(item == symbol ? SleekBluePalette.positiveGreen : SleekBluePalette.navyMutedInk)
                        }
                    }
                }
            }
        }
        .card()
    }

    private func percent(_ value: Double?, signed: Bool = true) -> String {
        value.map { String(format: signed ? "%+.1f%%" : "%.1f%%", $0) } ?? "N/A"
    }

    private func month(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).year())
    }

    private func summaryCard(_ history: PriceHistory, _ stats: HistoryStats) -> some View {
        let step = max(1, stats.bars.count / 300)
        var points = stride(from: 0, to: stats.bars.count, by: step).map { stats.bars[$0] }
        if let last = stats.bars.last { points.append(last) }
        let fall = stats.worstFall
        let short = period.years.map { stats.spanYears < Double($0) - 0.1 } ?? false

        return VStack(alignment: .leading, spacing: 8) {
            Text(history.name).font(.headline)
            Text("\(history.symbol) · \(history.currency) · \(month(stats.bars[0].date)) to today")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            if short {
                Text("History is shorter than the period you chose.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.negativeRed)
            }
            if !history.isDaily {
                Text("Yahoo sent less than daily data, so falls may look smaller than they were.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.negativeRed)
            }
            Chart(points.indices, id: \.self) { i in
                LineMark(x: .value("Date", points[i].date), y: .value("Price", points[i].close))
                    .foregroundStyle(SleekBluePalette.positiveGreen)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 180)

            ValueRow(title: "Total change", value: percent(stats.totalReturnPct))
            ValueRow(title: "Average per year", value: percent(stats.perYearPct))
            ValueRow(title: "Typical yearly swing", subtitle: "Volatility. Higher means a bumpier ride.",
                     value: percent(stats.volatilityPct, signed: false))
            ValueRow(title: "Biggest fall",
                     subtitle: fall.pct < 0
                        ? "\(month(fall.peak)) to \(month(fall.trough)). " + (fall.recovered.map { "Recovered \(month($0))." } ?? "Not yet recovered.")
                        : nil,
                     value: percent(fall.pct), valueColor: SleekBluePalette.negativeRed)
            ValueRow(title: "Below its high in this period", value: percent(stats.belowPeakPct))
            if let average = stats.vsAverage200Pct {
                ValueRow(title: "Against its 200-day average", value: percent(average))
            }
        }
        .card()
    }

    @ViewBuilder
    private func comparisonCard(_ history: PriceHistory, _ stats: HistoryStats) -> some View {
        if history.symbol != Self.benchmarkSymbol, let benchmark,
           // Compare the same dates, even when the instrument is younger than the period.
           let other = HistoryStats.make(bars: benchmark.bars.filter { $0.date >= stats.bars[0].date }, years: nil) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Compared with the S&P 500").font(.subheadline.weight(.bold))
                compareRow("", "This", "S&P 500")
                compareRow("Per year", percent(stats.perYearPct), percent(other.perYearPct))
                compareRow("Total", percent(stats.totalReturnPct), percent(other.totalReturnPct))
                compareRow("Biggest fall", percent(stats.worstFall.pct), percent(other.worstFall.pct))
                compareRow("Yearly swing", percent(stats.volatilityPct, signed: false), percent(other.volatilityPct, signed: false))
                if history.currency != "USD" {
                    Text("The S&P 500 is in USD and this is in \(history.currency). Exchange rates are not included.")
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }
            }
            .card()
        }
    }

    private func compareRow(_ label: String, _ mine: String, _ theirs: String) -> some View {
        HStack {
            Text(label).frame(maxWidth: .infinity, alignment: .leading)
            Text(mine).fontWeight(.semibold).frame(width: 90, alignment: .trailing)
            Text(theirs).frame(width: 90, alignment: .trailing)
        }
        .font(.footnote)
        .monospacedDigit()
    }

    @ViewBuilder
    private func holdingCard(_ stats: HistoryStats) -> some View {
        if !stats.holdings.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("If you had bought in any month").font(.subheadline.weight(.bold))
                ForEach(stats.holdings) { item in
                    Divider()
                    ValueRow(title: "Held \(item.years) year\(item.years == 1 ? "" : "s")",
                             subtitle: "Per year: worst \(percent(item.worstPerYearPct)), middle \(percent(item.medianPerYearPct)), best \(percent(item.bestPerYearPct))",
                             value: String(format: "%.0f%% gained", item.positivePct))
                }
            }
            .card()
        }
    }

    @ViewBuilder
    private func yearsCard(_ stats: HistoryStats) -> some View {
        if !stats.calendarYears.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Year by year").font(.subheadline.weight(.bold))
                ForEach(stats.calendarYears) { item in
                    HStack {
                        Text(String(item.year))
                        Spacer()
                        Text(percent(item.pct))
                            .foregroundStyle(item.pct >= 0 ? SleekBluePalette.positiveGreen : SleekBluePalette.negativeRed)
                    }
                    .font(.footnote)
                    .monospacedDigit()
                }
                Text("The newest year runs to today.")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
            .card()
        }
    }
}
