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
                }

                Section("World Indices — Daily & Rolling Annualized") {
                    ForEach(marketService.indices) { idx in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(idx.name).font(.headline)
                                    Text("\(idx.region) • \(idx.symbol)").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing) {
                                    Text(String(format: "%.2f", idx.currentPrice))
                                        .font(.headline.monospacedDigit())
                                    Text(String(format: "%+.2f%% Today", idx.dailyChangePct))
                                        .font(.caption.bold())
                                        .foregroundStyle(idx.dailyChangePct >= 0 ? .green : .red)
                                }
                            }
                            HStack(spacing: 12) {
                                ReturnBadge(label: "1Y", value: idx.oneYearReturnPct)
                                ReturnBadge(label: "5Y", value: idx.cagr5Y)
                                ReturnBadge(label: "10Y", value: idx.cagr10Y)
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
    let value: Double
    var body: some View {
        VStack(spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(String(format: "%.1f%%", value))
                .font(.caption2.bold())
                .foregroundStyle(value >= 0 ? .green : .red)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6))
    }
}
