import SwiftUI
import Charts

/// Which comparison column is being changed.
enum ComparisonSlot: String, Identifiable {
    case index = "Index"
    case competitor = "Competitor"
    var id: String { rawValue }
}

enum PeerPick {
    case instrument(SavedInstrument)
    case remove
    case automatic
}

/// The index and competitor in use for one instrument.
struct ResolvedPeers {
    var symbol = ""
    var index: SavedInstrument?
    var competitor: SavedInstrument?
    var competitorKind = "Competitor"
}

/// The selected instrument, its index and a competitor over the same dates.
struct ComparisonCard: View {
    let peers: ResolvedPeers
    let compared: [ComparedSeries]
    let isLoading: Bool
    let onChange: (ComparisonSlot) -> Void

    private static let colors: [Color] = [SleekBluePalette.positiveGreen, AppTheme.bronze, Color.blue]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Side by side").font(.subheadline.weight(.bold))

            if isLoading {
                ProgressView("Finding the index and competitor…")
            } else {
                slotRow(.index, peer: peers.index, kind: "Index")
                slotRow(.competitor, peer: peers.competitor, kind: peers.competitorKind)
            }

            if compared.count > 1 {
                Text("Growth of 100 since \(compared[0].stats.bars[0].date.formatted(.dateTime.month(.abbreviated).year()))")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                chart

                row("", compared.map { $0.symbol }, bold: true)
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

    private func slotRow(_ slot: ComparisonSlot, peer: SavedInstrument?, kind: String) -> some View {
        Button {
            onChange(slot)
        } label: {
            ValueRow(
                title: peer?.name ?? "No \(slot.rawValue.lowercased()) found",
                subtitle: peer == nil ? nil : kind,
                value: peer == nil ? "Add" : "Change",
                valueColor: SleekBluePalette.positiveGreen)
        }
        .buttonStyle(.plain)
    }

    private var chart: some View {
        Chart {
            ForEach(compared) { item in
                let base = item.points[0].close
                ForEach(item.points.indices, id: \.self) { i in
                    LineMark(x: .value("Date", item.points[i].date),
                             y: .value("Growth", item.points[i].close / base * 100))
                        .foregroundStyle(by: .value("Name", item.symbol))
                }
            }
        }
        .chartForegroundStyleScale(domain: compared.map { $0.symbol }, range: Array(Self.colors.prefix(compared.count)))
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
    let onPick: (PeerPick) -> Void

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
                        pick(.instrument(SavedInstrument(symbol: match.symbol, name: match.name)))
                    } label: {
                        ValueRow(title: match.name, subtitle: "\(match.symbol) · \(match.exchange)", value: "")
                    }
                }

                if slot == .index && matches.isEmpty {
                    ForEach(SavedInstrument.commonIndices) { index in
                        Button(index.name) { pick(.instrument(index)) }
                    }
                }

                Button("Use the suggestion") { pick(.automatic) }
                Button("Remove from comparison", role: .destructive) { pick(.remove) }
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

    private func pick(_ choice: PeerPick) {
        onPick(choice)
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

/// Keeps its own typing state, so that a key press redraws only this card.
struct InstrumentSearchCard: View {
    let saved: [SavedInstrument]
    let selectedSymbol: String
    let onSelect: (SavedInstrument) -> Void
    let onAdd: (SavedInstrument) -> Void
    let onRemove: (String) -> Void

    @State private var query = ""
    @State private var matches: [SymbolMatch] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Search and add a share, ETF or index", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .frame(minHeight: 36)
            ForEach(matches) { match in
                Divider()
                Button {
                    let instrument = SavedInstrument(symbol: match.symbol, name: match.name)
                    query = ""
                    matches = []
                    onAdd(instrument)
                    onSelect(instrument)
                } label: {
                    ValueRow(title: match.name, subtitle: "\(match.symbol) · \(match.exchange)", value: "Add",
                             valueColor: SleekBluePalette.positiveGreen)
                }
                .buttonStyle(.plain)
            }
            if matches.isEmpty && !saved.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(saved) { item in chip(item) }
                    }
                }
            }
        }
        .card()
        .task(id: query) { await search() }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else {
            matches = []
            return
        }
        try? await Task.sleep(nanoseconds: 350_000_000)
        if Task.isCancelled { return }
        let found = (try? await HistoryService.search(text)) ?? []
        if Task.isCancelled { return }
        matches = found
    }

    private func chip(_ item: SavedInstrument) -> some View {
        let isSelected = item.symbol == selectedSymbol
        return HStack(spacing: 0) {
            Button {
                onSelect(item)
            } label: {
                Text(item.name)
                    .lineLimit(1)
                    .frame(maxWidth: 150)
                    .padding(.leading, 12)
                    .frame(minHeight: 44)
            }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            Button {
                onRemove(item.symbol)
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
}
