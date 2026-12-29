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
    @AppStorage("historyComparisonPeers") private var peersData = Data()

    @State private var query = ""
    @State private var matches: [SymbolMatch] = []
    @State private var histories: [String: PriceHistory] = [:]
    @State private var failed: Set<String> = []
    @State private var message: String?
    @State private var changingSlot: ComparisonSlot?
    @State private var attempt = 0

    private var history: PriceHistory? { histories[symbol] }

    private var stats: HistoryStats? {
        history.flatMap { HistoryStats.make(bars: $0.bars, years: period.years) }
    }

    private var saved: [SavedInstrument] {
        (try? JSONDecoder().decode([SavedInstrument].self, from: savedData)) ?? watchlist
    }

    private var storedPeers: [String: PeerChoice] {
        (try? JSONDecoder().decode([String: PeerChoice].self, from: peersData)) ?? [:]
    }

    private var peers: PeerChoice {
        storedPeers[symbol] ?? PeerSuggestions.suggest(for: symbol)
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

    private func setPeer(_ instrument: SavedInstrument?, in slot: ComparisonSlot) {
        var choice = peers
        switch slot {
        case .index: choice.index = instrument
        case .competitor: choice.competitor = instrument
        }
        var all = storedPeers
        all[symbol] = choice
        peersData = (try? JSONEncoder().encode(all)) ?? peersData
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                searchCard
                Picker("Period", selection: $period) {
                    ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if let message, history == nil {
                    VStack(spacing: 10) {
                        Text(message).font(.footnote).multilineTextAlignment(.center)
                        Button("Try again") { attempt += 1 }.buttonStyle(PrimaryButtonStyle())
                    }
                    .card()
                } else if history == nil {
                    ProgressView("Loading daily prices…").padding(.top, 24)
                } else if let history, let stats {
                    summaryCard(history, stats)
                    ComparisonCard(
                        selected: history, selectedStartDate: stats.bars[0].date, choice: peers,
                        histories: histories, failed: failed,
                        onChange: { changingSlot = $0 })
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
        .task(id: "\(symbol)|\(peers.index?.symbol ?? "")|\(peers.competitor?.symbol ?? "")|\(attempt)") { await load() }
        .sheet(item: $changingSlot) { slot in
            PeerPickerSheet(slot: slot) { setPeer($0, in: slot) }
        }
        .task(id: query) { await search() }
    }

    // MARK: Loading

    private func load() async {
        message = nil
        let wanted = [symbol, peers.index?.symbol, peers.competitor?.symbol].compactMap { $0 }
        // The selected instrument comes first, so its figures show while the others load.
        for item in wanted where histories[item] == nil {
            do {
                let loaded = try await HistoryService.history(symbol: item)
                if Task.isCancelled { return }
                histories[item] = loaded
                failed.remove(item)
            } catch {
                if Task.isCancelled { return }
                failed.insert(item)
                if item == symbol { message = error.localizedDescription }
            }
        }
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

    // MARK: Cards

    private var searchCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Search and add a share, ETF or index", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .frame(minHeight: 36)
            ForEach(matches) { match in
                Divider()
                Button {
                    add(SavedInstrument(symbol: match.symbol, name: match.name))
                    symbol = match.symbol
                    query = ""
                    matches = []
                } label: {
                    ValueRow(title: match.name, subtitle: "\(match.symbol) · \(match.exchange)", value: "Add",
                             valueColor: SleekBluePalette.positiveGreen)
                }
                .buttonStyle(.plain)
            }
            if matches.isEmpty && !saved.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(saved) { item in savedChip(item) }
                    }
                }
            }
        }
        .card()
    }

    private func savedChip(_ item: SavedInstrument) -> some View {
        let isSelected = item.symbol == symbol
        return HStack(spacing: 0) {
            Button {
                symbol = item.symbol
            } label: {
                Text(item.name)
                    .lineLimit(1)
                    .frame(maxWidth: 150)
                    .padding(.leading, 12)
                    .frame(minHeight: 44)
            }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            Button {
                remove(item.symbol)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .frame(width: 36, height: 44)
            }
            .accessibilityLabel("Remove \(item.name)")
        }
        .font(.caption.weight(.semibold))
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? SleekBluePalette.crispIceBlue : SleekBluePalette.darkBlueInk)
        .background(isSelected ? SleekBluePalette.royalBlue : SleekBluePalette.softSkyTint, in: Capsule())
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
