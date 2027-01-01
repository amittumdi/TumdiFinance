import SwiftUI
import Charts

/// Facts from past daily prices for one instrument, next to its index and a competitor.
struct HistoryAnalysisView: View {
    /// Starting content of the saved list, until the person changes it.
    let watchlist: [SavedInstrument]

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

    // Stored, so that the choices survive leaving the screen and closing the app.
    @AppStorage("historySymbol") private var symbol = "^GSPC"
    @AppStorage("historyPeriod") private var period: Period = .ten
    @AppStorage("historySavedInstruments") private var savedData = Data()
    @AppStorage("historyPeerOverrides") private var overridesData = Data()

    @State private var histories: [String: PriceHistory] = [:]
    @State private var suggestions: [String: PeerSuggestion] = [:]
    @State private var resolved = ResolvedPeers()
    @State private var report: HistoryReport?
    @State private var message: String?
    @State private var changingSlot: ComparisonSlot?
    @State private var attempt = 0

    private var saved: [SavedInstrument] {
        (try? JSONDecoder().decode([SavedInstrument].self, from: savedData)) ?? watchlist
    }

    private var overrides: [String: PeerOverride] {
        (try? JSONDecoder().decode([String: PeerOverride].self, from: overridesData)) ?? [:]
    }

    private func save(_ list: [SavedInstrument]) {
        savedData = (try? JSONEncoder().encode(list)) ?? savedData
    }

    private func add(_ instrument: SavedInstrument) {
        if !saved.contains(where: { $0.symbol == instrument.symbol }) {
            save(saved + [instrument])
        }
    }

    private func remove(_ symbolToRemove: String) {
        save(saved.filter { $0.symbol != symbolToRemove })
    }

    private func setPeer(_ pick: PeerPick, in slot: ComparisonSlot) {
        var all = overrides
        var choice = all[symbol] ?? PeerOverride()
        var instrument: SavedInstrument? = nil
        var chosen = true
        switch pick {
        case .instrument(let value): instrument = value
        case .remove: break
        case .automatic: chosen = false
        }
        switch slot {
        case .index: (choice.index, choice.indexChosen) = (instrument, chosen)
        case .competitor: (choice.competitor, choice.competitorChosen) = (instrument, chosen)
        }
        all[symbol] = choice
        overridesData = (try? JSONEncoder().encode(all)) ?? overridesData
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                NavigationLink {
                    SectorOutlookView()
                } label: {
                    HStack {
                        ValueRow(title: "Sector outlook", subtitle: "What followed similar times in history", value: "")
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    .card()
                }
                .buttonStyle(.plain)

                InstrumentSearchCard(
                    saved: saved, selectedSymbol: symbol,
                    onSelect: { symbol = $0.symbol },
                    onAdd: { add($0) },
                    onRemove: { remove($0) })
                Picker("Period", selection: $period) {
                    ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if let message {
                    VStack(spacing: 10) {
                        Text(message).font(.footnote).multilineTextAlignment(.center)
                        Button("Try again") { attempt += 1 }.buttonStyle(PrimaryButtonStyle())
                    }
                    .card()
                } else if let report, report.symbol == symbol, report.years == period.years,
                          let history = histories[symbol], let stats = report.stats {
                    if !symbol.hasPrefix("^") {
                        NavigationLink {
                            ScoreCardView(symbol: symbol)
                        } label: {
                            Label("Score card: buy, hold or sell?", systemImage: "gauge.with.needle")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                    summaryCard(history, stats, report.points)
                    ComparisonCard(
                        peers: resolved, compared: report.compared,
                        isLoading: resolved.symbol != symbol,
                        onChange: { changingSlot = $0 })
                    holdingCard(stats)
                    yearsCard(stats)
                    Text("Calculated from Yahoo Finance daily closes. Price indices leave out dividends. Past results do not predict future results, and this is not investment advice.")
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ProgressView("Loading daily prices…").padding(.top, 24)
                }
            }
            .padding(16)
        }
        .refreshable {
            for item in histories.keys { DataCache.expire(PriceHistory.self, key: "prices-\(item)") }
            histories = [:]
            report = nil
            attempt += 1
        }
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
        .navigationTitle("History Analysis")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(symbol)|\(period.rawValue)|\(overridesData.hashValue)|\(attempt)") { await load() }
        .sheet(item: $changingSlot) { slot in
            PeerPickerSheet(slot: slot) { setPeer($0, in: slot) }
        }
    }

    // MARK: Loading

    /// Loads once per symbol; later calls reuse what is already here.
    private func history(for item: String) async -> PriceHistory? {
        if let cached = histories[item] { return cached }
        guard let loaded = try? await HistoryService.history(symbol: item) else { return nil }
        histories[item] = loaded
        return loaded
    }

    private func load() async {
        message = nil
        let current = symbol
        let years = period.years

        // 1. The selected instrument, shown as soon as it is there.
        do {
            if histories[current] == nil {
                histories[current] = try await HistoryService.history(symbol: current)
            }
        } catch {
            if !Task.isCancelled { message = error.localizedDescription }
            return
        }
        guard !Task.isCancelled, let selected = histories[current] else { return }
        if report?.symbol != current || report?.years != years {
            let first = await HistoryReport.build(selected: selected, peers: [], years: years)
            if Task.isCancelled { return }
            report = first
            if first.stats == nil {
                message = "There is not enough price history for this period."
                return
            }
        }

        // 2. Its sector index and a competitor.
        var suggestion = suggestions[current]
        if suggestion == nil {
            let profile = await HistoryService.profile(symbol: current)
            let related = current.hasPrefix("^") ? [] : await HistoryService.related(symbol: current)
            let found = PeerFinder.suggestion(symbol: current, profile: profile, related: related)
            if Task.isCancelled { return }
            // Without company details, ask again next time instead of keeping a poor guess.
            if profile != nil { suggestions[current] = found }
            suggestion = found
        }
        guard let suggestion else { return }

        let choice = overrides[current] ?? PeerOverride()
        var peers = ResolvedPeers(symbol: current)
        var loaded: [PriceHistory] = []

        if choice.indexChosen {
            peers.index = choice.index
            if let index = choice.index, let data = await history(for: index.symbol) { loaded.append(data) }
        } else {
            for index in suggestion.indices {
                if let data = await history(for: index.symbol) {
                    peers.index = index
                    loaded.append(data)
                    break
                }
            }
        }

        if choice.competitorChosen {
            peers.competitor = choice.competitor
            if let other = choice.competitor, let data = await history(for: other.symbol) { loaded.append(data) }
        } else {
            for candidate in suggestion.competitors.prefix(6) {
                if let data = await history(for: candidate.symbol),
                   !PeerFinder.isSameCompany(data.name, selected.name) {
                    peers.competitor = SavedInstrument(symbol: candidate.symbol, name: data.name)
                    peers.competitorKind = candidate.kind.rawValue
                    loaded.append(data)
                    break
                }
            }
        }

        var seen: Set<String> = [current]
        let unique = loaded.filter { seen.insert($0.symbol).inserted }
        let full = await HistoryReport.build(selected: selected, peers: unique, years: years)
        if Task.isCancelled { return }
        resolved = peers
        report = full
    }

    // MARK: Cards

    private func percent(_ value: Double?, signed: Bool = true) -> String {
        value.map { String(format: signed ? "%+.1f%%" : "%.1f%%", $0) } ?? "N/A"
    }

    private func month(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).year())
    }

    private func summaryCard(_ history: PriceHistory, _ stats: HistoryStats, _ points: [PriceBar]) -> some View {
        let fall = stats.worstFall
        let short = period.years.map { stats.spanYears < Double($0) - 0.1 } ?? false

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(history.name).font(.headline)
                Spacer()
                let isSaved = saved.contains { $0.symbol == history.symbol }
                Button {
                    if isSaved {
                        remove(history.symbol)
                    } else {
                        add(SavedInstrument(symbol: history.symbol, name: history.name))
                    }
                } label: {
                    Image(systemName: isSaved ? "star.fill" : "star")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(isSaved ? "Remove from saved" : "Save")
            }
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
