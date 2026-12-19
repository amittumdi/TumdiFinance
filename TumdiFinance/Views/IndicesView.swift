import SwiftUI

struct IndicesView: View {
    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Label("Live FX: 1 EUR = INR", systemImage: "arrow.left.arrow.right")
                        Spacer()
                        Text(String(format: "₹%.2f", marketService.eurInrRate))
                            .font(.headline.bold())
                            .monospacedDigit()
                    }
                    HStack {
                        Label("Last Refresh", systemImage: "clock.arrow.circlepath")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let updated = marketService.lastUpdated {
                            Text(updated.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Cached / Not yet refreshed")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("World Indices — Dynamic YTD, Trend & CAGRs") {
                    ForEach(marketService.indices) { idx in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(idx.name).font(.headline)
                                    Text("\(idx.region) • \(idx.symbol)").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing) {
                                    Text(idx.currentPrice > 0 ? String(format: "%.2f", idx.currentPrice) : "--")
                                        .font(.headline.monospacedDigit())
                                    Text(String(format: "%+.2f%% Today", idx.dailyChangePct))
                                        .font(.caption.bold())
                                        .foregroundStyle(idx.dailyChangePct >= 0 ? .green : .red)
                                }
                            }

                            // Trend context row: 200-Day SMA & Distance from 52W High
                            HStack(spacing: 12) {
                                if let sma = idx.sma200, idx.currentPrice > 0 {
                                    let diffPct = ((idx.currentPrice - sma) / sma) * 100.0
                                    Label(String(format: "200D SMA: %+.1f%%", diffPct), systemImage: "waveform.path.ecg")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(diffPct >= 0 ? .green : .orange)
                                }
                                if let distHigh = idx.distanceFrom52WHighPct {
                                    Label(String(format: "52W High: %+.1f%%", distHigh), systemImage: "arrow.up.to.line")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(distHigh >= -5 ? .green : .secondary)
                                }
                            }

                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                                ReturnBadge(label: "YTD", value: idx.ytdReturnPct)
                                ReturnBadge(label: "1Y", value: idx.currentPrice > 0 ? idx.oneYearReturnPct : nil)
                                ReturnBadge(label: "5Y", value: idx.cagr5Y)
                                ReturnBadge(label: "10Y", value: idx.cagr10Y)
                                ReturnBadge(label: "15Y", value: idx.cagr15Y)
                                ReturnBadge(label: "20Y", value: idx.cagr20Y)
                                ReturnBadge(label: "30Y", value: idx.cagr30Y)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .refreshable {
                await marketService.refreshLiveQuotes()
            }
            .navigationTitle("World Indices")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if marketService.isLoading { ProgressView() }
                    else { Button { Task { await marketService.refreshLiveQuotes() } } label: { Image(systemName: "arrow.clockwise") } }
                }
            }
        }
    }
}

struct ReturnBadge: View {
    let label: String
    let value: Double?

    var body: some View {
        VStack(spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            if let v = value {
                Text(String(format: "%+.1f%%", v))
                    .font(.caption2.bold())
                    .foregroundStyle(v >= 0 ? .green : .red)
            } else {
                Text("N/A")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6))
    }
}
