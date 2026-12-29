import SwiftUI

struct IndicesView: View {
    @Environment(\.colorScheme) private var colorScheme
    private var glassTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 3)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String
    @Binding var activeProfileID: String
    @State private var showIndexPicker = false

    @State private var selectedSymbol: String?

    private func instrumentCard(_ idx: WorldIndexSnapshot) -> some View {
        let selected = selectedSymbol ?? marketService.indices.first?.symbol
        let isSelected = selected == idx.symbol
        let change = idx.oneYearReturnPct
        let changeText = change.map { String(format: "%+.1f%%", $0) } ?? "N/A"
        let changeColor = change.map { $0 >= 0 ? SleekBluePalette.positiveGreen : SleekBluePalette.negativeRed }
            ?? SleekBluePalette.navyMutedInk
        let spark = idx.spark ?? []

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                selectedSymbol = idx.symbol
            } label: {
                if isSelected {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(idx.name), past year")
                            .font(.subheadline.weight(.bold))
                        Text(changeText)
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .foregroundStyle(changeColor)
                        if spark.count > 1 {
                            Sparkline(values: spark, color: changeColor, height: 96)
                            HStack {
                                Text("Low \(String(format: "%.2f", spark.min() ?? 0))")
                                Spacer()
                                Text("High \(String(format: "%.2f", spark.max() ?? 0))")
                            }
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                } else {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(idx.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                            Text(idx.region).font(.caption).foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                        Spacer()
                        Sparkline(values: spark, color: changeColor, height: 28)
                            .frame(width: 80)
                        Text(changeText)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(changeColor)
                            .monospacedDigit()
                            .frame(minWidth: 64, alignment: .trailing)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the large chart, price and returns")

            if isSelected {
                Divider()
                instrumentDetail(idx)
            }
        }
        .card()
    }

    private func instrumentDetail(_ idx: WorldIndexSnapshot) -> some View {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(idx.name)
                                            .font(.headline.bold())
                                        Text(idx.kind == .etc ? "ETC" : "INDEX")
                                            .font(.system(.caption2, weight: .bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background((idx.kind == .etc ? Color.amber : Color.blue).opacity(0.16), in: Capsule())
                                            .foregroundStyle(idx.kind == .etc ? .orange : .blue)
                                    }
                                    Text("\(idx.region) • \(idx.symbol)")
                                        .font(.caption)
                                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                                }
                                Spacer()
                                Text(idx.currentPrice > 0 ? String(format: "%.2f", idx.currentPrice) : "--")
                                    .font(.title3.bold().monospacedDigit())
                            }

                            HStack(spacing: 12) {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.up.to.line")
                                        .font(.caption2)
                                        .foregroundStyle(SleekBluePalette.positiveGreen)
                                    Text("52W High:")
                                        .font(.caption2)
                                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                                    Text(idx.high52W.map { String(format: "%.2f", $0) } ?? "--")
                                        .font(.caption2.bold().monospacedDigit())
                                }
                                Spacer()
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.down.to.line")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                    Text("52W Low:")
                                        .font(.caption2)
                                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                                    Text(idx.low52W.map { String(format: "%.2f", $0) } ?? "--")
                                        .font(.caption2.bold().monospacedDigit())
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .glassInset(theme: glassTheme, cornerRadius: 8)

                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                                ReturnBadge(label: "YTD", value: idx.ytdReturnPct)
                                ReturnBadge(label: "1Y", value: idx.oneYearReturnPct)
                                ReturnBadge(label: "5Y", value: idx.cagr5Y)
                                ReturnBadge(label: "10Y", value: idx.cagr10Y)
                                ReturnBadge(label: "15Y", value: idx.cagr15Y)
                                ReturnBadge(label: "20Y", value: idx.cagr20Y)
                                ReturnBadge(label: "30Y", value: idx.cagr30Y)
                            }
                        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Section Header + Manage Button
                    HStack {
                        Text("Indices & ETCs (\(marketService.indices.count)/\(MarketDataService.maxSelectedIndices))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                        Spacer()
                        Button {
                            showIndexPicker = true
                        } label: {
                            Label("Choose Indices & ETCs", systemImage: "slider.horizontal.3")
                                .font(.caption.bold())
                        }
                    }
                    .padding(.horizontal, 4)

                    ForEach(marketService.indices) { idx in
                        instrumentCard(idx)
                    }


                    // FX & Refresh Status Tile
                    VStack(spacing: 8) {
                        HStack {
                            Label("Live FX: 1 EUR = INR", systemImage: "arrow.left.arrow.right")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text(marketService.hasLiveFX ? String(format: "₹%.2f", marketService.eurInrRate) : "N/A")
                            if !marketService.fxSource.isEmpty {
                                Text(marketService.fxAsOf.map { "\(marketService.fxSource), \($0.formatted(date: .omitted, time: .shortened))" } ?? marketService.fxSource)
                                    .font(.caption2)
                                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                                    .font(.headline.bold())
                                .monospacedDigit()
                        }
                        }
                        Divider()
                        HStack {
                            Label("Last Refresh", systemImage: "clock.arrow.circlepath")
                                .font(.caption)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                            Spacer()
                            if let updated = marketService.lastUpdated {
                                Text(updated.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                            } else {
                                Text("Cached / Not yet refreshed")
                                    .font(.caption)
                                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                            }
                            Button {
                                Task {
                                    await marketService.refreshLiveQuotes(force: true)
                                }
                            } label: {
                                if marketService.isLoading {
                                    ProgressView()
                                        .controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.caption.bold())
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Refresh now")
                        }
                    }
                    .foregroundStyle(glassTheme.heroPrimaryInk)
                    .padding(16)
                    .glassHero(theme: glassTheme, cornerRadius: 22)

                    Text("Prices and EUR/INR: Yahoo Finance. Some exchanges are delayed.")
                        .font(.caption2)
                        .foregroundStyle(.secondary.opacity(0.8))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 6)
                        .padding(.bottom, 16)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
            .background(glassTheme.ambientGlassGradient.ignoresSafeArea())
            // Keeps the exchange rate current while this tab is open.
            .task {
                while !Task.isCancelled {
                    await marketService.refreshFX()
                    try? await Task.sleep(nanoseconds: 60_000_000_000)
                }
            }
            .refreshable {
                await marketService.refreshLiveQuotes(force: true)
            }
            .navigationBarTitleDisplayMode(.large)
            .navigationTitle("Markets")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ProfileToolbarButton(activeProfileID: $activeProfileID)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showIndexPicker = true
                    } label: {
                        Image(systemName: "checklist")
                    }
                    .accessibilityLabel("Choose Indices & ETCs")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if marketService.isLoading {
                        ProgressView()
                    } else {
                        Button {
                            Task { await marketService.refreshLiveQuotes(force: true) }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }
            .sheet(isPresented: $showIndexPicker) {
                IndexPickerSheet(
                    selectedSymbols: marketService.selectedSymbols,
                    onSave: { newSelection in
                        marketService.updateSelectedSymbols(newSelection)
                    }
                )
            }
        }
    }
}

private extension Color {
    static let amber = Color(red: 0.92, green: 0.62, blue: 0.05)
}

struct ReturnBadge: View {
    @Environment(\.colorScheme) private var colorScheme

    private var tileTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 3)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }
    let label: String
    let value: Double?

    var body: some View {
        VStack(spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(SleekBluePalette.navyMutedInk)
            if let v = value {
                Text(String(format: "%+.1f%%", v))
                    .font(.caption2.bold())
                    .foregroundStyle(v >= 0 ? SleekBluePalette.positiveGreen : SleekBluePalette.negativeRed)
            } else {
                Text("N/A")
                    .font(.caption2.bold())
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .glassInset(theme: tileTheme, cornerRadius: 6)
    }
}

private struct IndexPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draftSelection: Set<String>
    let onSave: ([String]) -> Void

    init(selectedSymbols: [String], onSave: @escaping ([String]) -> Void) {
        _draftSelection = State(initialValue: Set(selectedSymbols))
        self.onSave = onSave
    }

    private var indexCatalog: [IndexCatalogItem] {
        MarketDataService.availableCatalog.filter { $0.kind == .index }
    }

    private var etcCatalog: [IndexCatalogItem] {
        MarketDataService.availableCatalog.filter { $0.kind == .etc }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Select up to \(MarketDataService.maxSelectedIndices) indices and ETCs from Yahoo Finance. Selected: \(draftSelection.count)/\(MarketDataService.maxSelectedIndices).")
                        .font(.caption)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }

                Section("Famous Gold & Commodity ETCs") {
                    ForEach(etcCatalog) { item in
                        catalogRow(for: item)
                    }
                }

                Section("Available World Indices") {
                    ForEach(indexCatalog) { item in
                        catalogRow(for: item)
                    }
                }
            }
            .navigationTitle("Choose Indices & ETCs")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let ordered = MarketDataService.availableCatalog
                            .map { $0.symbol }
                            .filter { draftSelection.contains($0) }
                        onSave(ordered)
                        dismiss()
                    }
                    .disabled(draftSelection.isEmpty)
                }
            }
        }
    }

    private func catalogRow(for item: IndexCatalogItem) -> some View {
        let isSelected = draftSelection.contains(item.symbol)
        let limitReached = draftSelection.count >= MarketDataService.maxSelectedIndices && !isSelected
        return Button {
            if isSelected {
                draftSelection.remove(item.symbol)
            } else if !limitReached {
                draftSelection.insert(item.symbol)
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(limitReached ? .secondary : .primary)
                    Text("\(item.region) • \(item.symbol)")
                        .font(.caption)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.body.weight(isSelected ? .bold : .regular))
                    .foregroundStyle(isSelected ? SleekBluePalette.softSkyTint : SleekBluePalette.navyMutedInk)
                    .padding(4)
                    .background(
                        isSelected ? SleekBluePalette.darkBlueInk : Color.clear,
                        in: Circle()
                    )
            }
        }
        .disabled(limitReached)
    }
}
