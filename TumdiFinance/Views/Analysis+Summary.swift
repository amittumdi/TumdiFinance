import SwiftUI
import SwiftData
import Charts

extension AnalysisAIView {
    // MARK: - 4. Macro, Geopolitics & Stocks to Watch Summary
    var macroGeoSummaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Macro & Geopolitical Summary · Stocks to Watch", systemImage: "sparkles")
                .font(.headline)

            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if let summary {
                Text(summary.headline)
                    .font(.subheadline.bold())

                VStack(alignment: .leading, spacing: 6) {
                    Text(summary.macroOverview)
                        .font(.caption)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                    Text(summary.geoOverview)
                        .font(.caption)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SleekBluePalette.softSkyTint)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(spacing: 8) {
                    ForEach(summary.stocksToWatch) { stock in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(stock.symbol)
                                        .font(.subheadline.bold())
                                    Text(stock.name)
                                        .font(.caption)
                                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                                }
                                Text(stock.reason)
                                    .font(.caption)
                                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                            }
                            Spacer()
                            Text(stock.stance)
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(stanceColor(stock.stance).opacity(0.16))
                                .foregroundStyle(stanceColor(stock.stance))
                                .clipShape(Capsule())
                        }
                        .padding(10)
                        .background(SleekBluePalette.softSkyTint)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            } else {
                Text(isLoading ? "Synthesizing macro, geopolitical, and sensitivity signals…" : "Pull down to generate the summary.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    func stanceColor(_ stance: String) -> Color {
        if stance.contains("Bullish") { return .green }
        if stance.contains("Defensive") { return .purple }
        return .orange
    }
}
