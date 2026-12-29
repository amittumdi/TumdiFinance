import SwiftUI
import Charts

/// Which comparison column is being changed.
enum ComparisonSlot: String, Identifiable {
    case index = "Index"
    case competitor = "Competitor"
    var id: String { rawValue }
}

private struct ComparedSeries: Identifiable {
    var id: String { instrument.symbol }
    let instrument: SavedInstrument
    let stats: HistoryStats
    let color: Color
}

/// The selected instrument, its index and a competitor over the same dates.
struct ComparisonCard: View {
    let selected: PriceHistory
    let selectedStartDate: Date
    let choice: PeerChoice
    let histories: [String: PriceHistory]
    let failed: Set<String>
    let onChange: (ComparisonSlot) -> Void

    private var series: [ComparedSeries] {
        var items: [(SavedInstrument, PriceHistory, Color)] = [
            (SavedInstrument(symbol: selected.symbol, name: selected.name), selected, SleekBluePalette.positiveGreen)
        ]
        for (peer, color) in [(choice.index, AppTheme.bronze), (choice.competitor, Color.blue)] {
            if let peer, peer.symbol != selected.symbol, let history = histories[peer.symbol],
               !items.contains(where: { $0.0.symbol == peer.symbol }) {
                items.append((peer, history, color))
            }
        }
        // Everyone starts on the first day that all of them have prices for.
        let latestStart = items.compactMap { $0.1.bars.first?.date }.max() ?? selectedStartDate
        let start = Calendar.current.startOfDay(for: max(selectedStartDate, latestStart))
        return items.compactMap { instrument, history, color in
            HistoryStats.make(bars: history.bars.filter { $0.date >= start }, years: nil)
                .map { ComparedSeries(instrument: instrument, stats: $0, color: color) }
        }
    }

    var body: some View {
        let compared = series

        VStack(alignment: .leading, spacing: 10) {
            Text("Side by side").font(.subheadline.weight(.bold))

            slotRow(.index, peer: choice.index)
            slotRow(.competitor, peer: choice.competitor)

            if compared.count > 1 {
                Text("Growth of 100 since \(compared[0].stats.bars[0].date.formatted(.dateTime.month(.abbreviated).year()))")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                chart(compared)

                row("", compared.map { $0.instrument.symbol }, bold: true)
                Divider()
                row("Per year", compared.map { percent($0.stats.perYearPct) })
                row("Total", compared.map { percent($0.stats.totalReturnPct) })
                row("Biggest fall", compared.map { percent($0.stats.worstFall.pct) })
                row("Yearly swing", compared.map { percent($0.stats.volatilityPct, signed: false) })
                row("Below high", compared.map { percent($0.stats.belowPeakPct) })

                Text("Each is measured in its own currency. Exchange rates are not included, and price indices leave out dividends.")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .card()
    }

    private func slotRow(_ slot: ComparisonSlot, peer: SavedInstrument?) -> some View {
        Button {
            onChange(slot)
        } label: {
            ValueRow(
                title: peer?.name ?? "Add \(slot.rawValue.lowercased())",
                subtitle: peer.map { failed.contains($0.symbol) ? "\(slot.rawValue): could not load" : slot.rawValue },
                value: peer == nil ? "Add" : "Change",
                valueColor: SleekBluePalette.positiveGreen)
        }
        .buttonStyle(.plain)
    }

    private func chart(_ compared: [ComparedSeries]) -> some View {
        Chart {
            ForEach(compared) { item in
                let bars = item.stats.bars
                let step = max(1, bars.count / 200)
                let base = bars[0].close
                ForEach(Array(stride(from: 0, to: bars.count, by: step)), id: \.self) { i in
                    LineMark(x: .value("Date", bars[i].date), y: .value("Growth", bars[i].close / base * 100))
                        .foregroundStyle(by: .value("Name", item.instrument.symbol))
                }
            }
        }
        .chartForegroundStyleScale(domain: compared.map { $0.instrument.symbol }, range: compared.map { $0.color })
        .chartYScale(domain: .automatic(includesZero: false))
        .frame(height: 180)
    }

    private func percent(_ value: Double?, signed: Bool = true) -> String {
        value.map { String(format: signed ? "%+.1f%%" : "%.1f%%", $0) } ?? "N/A"
    }

    private func row(_ label: String, _ values: [String], bold: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(label).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(values.indices, id: \.self) { i in
                Text(values[i])
                    .fontWeight(bold || i == 0 ? .semibold : .regular)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 70, alignment: .trailing)
            }
        }
        .font(.footnote)
        .monospacedDigit()
    }
}

/// Search for the index or competitor to compare with.
struct PeerPickerSheet: View {
    let slot: ComparisonSlot
    let onPick: (SavedInstrument?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var matches: [SymbolMatch] = []

    var body: some View {
        NavigationStack {
            List {
                TextField("Search by name or symbol", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                ForEach(matches) { match in
                    Button {
                        pick(SavedInstrument(symbol: match.symbol, name: match.name))
                    } label: {
                        ValueRow(title: match.name, subtitle: "\(match.symbol) · \(match.exchange)", value: "")
                    }
                }

                if slot == .index && matches.isEmpty {
                    ForEach(SavedInstrument.commonIndices) { index in
                        Button(index.name) { pick(index) }
                    }
                }

                Button("Remove from comparison", role: .destructive) { pick(nil) }
            }
            .navigationTitle(slot.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task(id: query) { await search() }
        }
        .presentationDetents([.medium, .large])
    }

    private func pick(_ instrument: SavedInstrument?) {
        onPick(instrument)
        dismiss()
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
}
