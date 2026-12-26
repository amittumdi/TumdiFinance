import SwiftUI
import SwiftData
import Charts

extension AnalysisAIView {
    // MARK: - 1. Yahoo Finance Ticker Selector (Verified Dropdown + Remove Wrong Entries)
    var tickerSelectorCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Yahoo Finance Ticker Selector", systemImage: "magnifyingglass.circle.fill")
                    .font(.headline)
                Spacer()
                if isLoading || isSearching { ProgressView() }
                if watchlistTickers.count > 1 {
                    Button("Reset List") {
                        resetWatchlistToDefaults()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SleekBluePalette.negativeRed)
                }
            }

            // Watchlist chips with an inline (x) delete button to remove any wrong entry
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(watchlistTickers, id: \.self) { ticker in
                        let isSelected = (ticker == selectedTicker)
                        HStack(spacing: 6) {
                            Button {
                                selectedTicker = ticker
                                selectedEvent = nil
                            } label: {
                                Text(ticker)
                                    .font(.caption.bold())
                            }
                            .buttonStyle(.plain)

                            if watchlistTickers.count > 1 {
                                Button {
                                    removeTicker(ticker)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(isSelected ? SleekBluePalette.softSkyTint.opacity(0.9) : SleekBluePalette.navyMutedInk)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove \(ticker)")
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(isSelected ? SleekBluePalette.darkBlueInk : SleekBluePalette.softSkyTint)
                        .foregroundStyle(isSelected ? SleekBluePalette.softSkyTint : SleekBluePalette.darkBlueInk)
                        .overlay(
                            Capsule()
                                .stroke(isSelected ? SleekBluePalette.darkBlueInk : SleekBluePalette.borderBlue, lineWidth: 1)
                        )
                        .clipShape(Capsule())
                    }
                }
            }

            // Search box — instant local catalog + live Yahoo Finance autocomplete dropdown
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                TextField("Search stock or index (tap a result below)", text: $searchQuery)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onChange(of: searchQuery) { _, newValue in
                        triggerYahooSearch(for: newValue)
                    }

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                        searchResults = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(SleekBluePalette.softSkyTint)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            if !searchResults.isEmpty {
                VStack(spacing: 0) {
                    ForEach(searchResults) { result in
                        Button {
                            selectVerifiedTicker(result)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.symbol)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                                    Text(result.shortname)
                                        .font(.caption)
                                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(result.exchange.isEmpty ? result.quoteType : result.exchange)
                                    .font(.caption2.weight(.medium))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
                                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                                    .clipShape(Capsule())
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                        }
                        .buttonStyle(.plain)

                        if result.id != searchResults.last?.id {
                            Divider()
                                .padding(.leading, 12)
                        }
                    }
                }
                .background(SleekBluePalette.softSkyTint)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            } else if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSearching {
                Text("No matching Yahoo Finance ticker found. Try a different stock or index name.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Helpers
    func removeTicker(_ ticker: String) {
        let list = watchlistTickers.filter { $0 != ticker }
        guard !list.isEmpty else { return }
        watchlistRaw = list.joined(separator: ",")
        if selectedTicker == ticker {
            selectedTicker = list[0]
            selectedEvent = nil
        }
    }

    func resetWatchlistToDefaults() {
        let defaults = ["^NDX", "URTH", "NVDA", "NFLX", "NVO", "^GSPC", "^GDAXI"]
        watchlistRaw = defaults.joined(separator: ",")
        selectedTicker = "^NDX"
        selectedEvent = nil
        searchQuery = ""
        searchResults = []
    }

    func triggerYahooSearch(for query: String) {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchResults = []
            isSearching = false
            return
        }

        // 1. Show instant local catalog matches right away (even on 1 character)
        let lower = trimmed.lowercased()
        searchResults = MacroAnalysisService.popularCatalog.filter {
            $0.symbol.lowercased().contains(lower) || $0.shortname.lowercased().contains(lower)
        }

        // 2. Skip live network hit for 1-char queries; debounce 350ms to prevent typing lag
        guard trimmed.count >= 3 else {
            isSearching = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            isSearching = true
            defer { isSearching = false }
            if let results = try? await MacroAnalysisService.shared.searchTickers(query: trimmed),
               !Task.isCancelled, !results.isEmpty {
                searchResults = results
            }
        }
    }

    func selectVerifiedTicker(_ item: YahooSearchResult) {
        var list = watchlistTickers
        let sym = item.symbol.uppercased()
        if !list.contains(sym) {
            list.insert(sym, at: 0)
            watchlistRaw = list.joined(separator: ",")
        }
        searchQuery = ""
        searchResults = []
        selectedTicker = sym
        selectedEvent = nil
    }
}
