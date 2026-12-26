import SwiftUI
import SwiftData
import Charts

extension AnalysisAIView {
    // MARK: - 3C. Technical Analysis (Trend, Moving Averages, RSI, MACD & Levels)
    var technicalAnalysisCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Technical Analysis (\(selectedTicker))", systemImage: "chart.xyaxis.line")
                    .font(.headline)
                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                Spacer()
                if let tech = technicalReport {
                    Text("\(tech.trendRegime) · \(tech.momentumScore)/100")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(SleekBluePalette.softSkyTint, in: Capsule())
                        .foregroundStyle(SleekBluePalette.royalBlue)
                        .monospacedDigit()
                }
            }

            if let tech = technicalReport {
                let zones = MacroCorrelationEngine.buildTechnicalZoneBreakdown(tech: tech, horizon: selectedHorizon)

                VStack(spacing: 6) {
                    zoneStatusRow(title: "Trend Structure", status: zones.trendStatus, tone: zones.trendTone)
                    zoneStatusRow(title: "Momentum (RSI/MACD)", status: zones.momentumStatus, tone: zones.momentumTone)
                    zoneStatusRow(title: "Volatility & Drawdown", status: zones.riskStatus, tone: zones.riskTone)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    metricBox("RSI (14)", String(format: "%.1f", tech.rsi14), rsiBadge(tech.rsi14))
                    metricBox("MACD Hist", String(format: "%+.2f%%", tech.macdHistogram), tech.macdHistogram >= 0 ? "Bullish" : "Bearish")
                    metricBox("Weekly Vol", String(format: "%.1f%%", tech.atrPct14), "ATR Proxy")
                    metricBox("SMA 20", String(format: "%.2f", tech.sma20), tech.latestClose >= tech.sma20 ? "Above" : "Below")
                    metricBox("SMA 50", String(format: "%.2f", tech.sma50), tech.latestClose >= tech.sma50 ? "Above" : "Below")
                    if let s200 = tech.sma200 {
                        metricBox("SMA 200", String(format: "%.2f", s200), tech.latestClose >= s200 ? "Above" : "Below")
                    } else {
                        metricBox("52W Drawdown", String(format: "%.1f%%", tech.drawdownFromHighPct), "From Peak")
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Support Zone")
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                        Text(String(format: "%.2f", tech.supportLevel))
                            .font(.subheadline.bold())
                            .foregroundStyle(SleekBluePalette.darkBlueInk)
                            .monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Resistance Zone")
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                        Text(String(format: "%.2f", tech.resistanceLevel))
                            .font(.subheadline.bold())
                            .foregroundStyle(SleekBluePalette.darkBlueInk)
                            .monospacedDigit()
                    }
                }
                .padding(10)
                .background(SleekBluePalette.crispIceBlue)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Investor Takeaway (\(selectedHorizon.title))")
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    Text(zones.investorTakeaway)
                        .font(.caption)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                    Text(tech.technicalSummary)
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SleekBluePalette.softSkyTint.opacity(0.65))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Text(isLoading ? "Computing moving averages, RSI & trend structure…" : "Pull down to compute technical indicators.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    func zoneStatusRow(title: String, status: String, tone: IndicatorTone) -> some View {
        let col = indicatorColor(tone)
        return HStack {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(SleekBluePalette.darkBlueInk)
            Spacer()
            Text(status)
                .font(.caption2.bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(col.opacity(0.14), in: Capsule())
                .foregroundStyle(col)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(SleekBluePalette.crispIceBlue)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    func indicatorColor(_ tone: IndicatorTone) -> Color {
        switch tone {
        case .green: return .green
        case .amber: return .orange
        case .red: return .red
        }
    }

    func rsiBadge(_ rsi: Double) -> String {
        if rsi >= 70 { return "Overbought" }
        if rsi <= 30 { return "Oversold" }
        return "Neutral Zone"
    }
}
