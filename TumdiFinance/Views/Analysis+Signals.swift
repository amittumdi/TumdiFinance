import SwiftUI
import SwiftData
import Charts

extension AnalysisAIView {
    // MARK: - 3A. Performance & Trend Signal Distribution Outlook (Beginner-Friendly)
    var performanceAndBuyHoldSellCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Outlook & Trend Signal Distribution", systemImage: "gauge.with.dots.needle.67percent")
                    .font(.headline)
                Spacer()
                if let stats = buyHoldSell {
                    Text(stats.verdict)
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(verdictColor(stats.verdict).opacity(0.16))
                        .foregroundStyle(verdictColor(stats.verdict))
                        .clipShape(Capsule())
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Picker("Horizon", selection: $horizonRaw) {
                    ForEach(AnalysisHorizon.allCases) { h in
                        Text(h.title).tag(h.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                Text(selectedHorizon.shortSubtitle)
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }

            if let perf = perfSnapshot {
                // Past & Current Performance Pills
                HStack(spacing: 8) {
                    perfPill("1M", perf.return1M)
                    perfPill("3M", perf.return3M)
                    perfPill("1Y", perf.return1Y)
                    perfPill("2Y", perf.return2Y)
                }

                // 52-Week Range Bar
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("52-Week Range")
                            .font(.caption.bold())
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                        Spacer()
                        Text(String(format: "%.2f – %.2f", perf.week52Low, perf.week52High))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    GeometryReader { geo in
                        let dotX = max(4, min(geo.size.width - 4, perf.positionIn52WRange * geo.size.width))
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color(.tertiarySystemGroupedBackground))
                                .frame(height: 8)
                            Capsule()
                                .fill(SleekBluePalette.royalBlue.opacity(0.35))
                                .frame(width: dotX, height: 8)
                            Circle()
                                .fill(SleekBluePalette.royalBlue)
                                .frame(width: 12, height: 12)
                                .offset(x: dotX - 6)
                        }
                    }
                    .frame(height: 12)
                }
            }

            if let stats = buyHoldSell {
                // Stacked Trend Signal Distribution Bar
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(SleekBluePalette.positiveGreen)
                                .frame(width: max(4, geo.size.width * CGFloat(stats.buyPct) / 100))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.orange)
                                .frame(width: max(4, geo.size.width * CGFloat(stats.holdPct) / 100))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(SleekBluePalette.negativeRed)
                                .frame(width: max(4, geo.size.width * CGFloat(stats.sellPct) / 100))
                        }
                    }
                    .frame(height: 12)

                    HStack {
                        Label("Buy \(stats.buyPct)%", systemImage: "circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(SleekBluePalette.positiveGreen)
                        Spacer()
                        Label("Hold \(stats.holdPct)%", systemImage: "circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.orange)
                        Spacer()
                        Label("Sell \(stats.sellPct)%", systemImage: "circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(SleekBluePalette.negativeRed)
                    }
                }

                Text(stats.summary)
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SleekBluePalette.softSkyTint)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                // What Might Happen Next (3 Scenarios)
                VStack(alignment: .leading, spacing: 8) {
                    Text("What Might Happen Next")
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                    scenarioRow(title: "Bull Case", text: stats.bullScenario, color: SleekBluePalette.positiveGreen, icon: "arrow.up.right.circle.fill")
                    scenarioRow(title: "Base Case", text: stats.baseScenario, color: .orange, icon: "arrow.right.circle.fill")
                    scenarioRow(title: "Risk Case", text: stats.riskScenario, color: SleekBluePalette.negativeRed, icon: "arrow.down.right.circle.fill")
                }

                Text("Note: Signal percentages are generated from price trends, macro links, and news headlines—not guaranteed financial advice.")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            } else {
                Text(isLoading ? "Calculating Trend Signal Distribution outlook…" : "Pull down to refresh outlook.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - 3B. What Influences This Stock? (Plain-English Macro & Policy Factors)
    var macroSensitivityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Label("What Influences \(selectedTicker)?", systemImage: "globe.europe.africa.fill")
                    .font(.headline)
                Text("Plain-English summary of how interest rates, oil, global stress, and the overall market affect this pick.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }

            if plainFactors.isEmpty {
                Text(isLoading ? "Analyzing macro factors…" : "Pull down to load macro & policy drivers.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            } else {
                ForEach(plainFactors) { factor in
                    let toneCol = toneColor(factor.tone)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: factor.icon)
                                .font(.caption)
                                .foregroundStyle(toneCol)
                            Text(factor.title)
                                .font(.subheadline.bold())
                            Spacer()
                            Text(factor.impactLabel)
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(toneCol.opacity(0.15))
                                .foregroundStyle(toneCol)
                                .clipShape(Capsule())
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color(.tertiarySystemGroupedBackground))
                                    .frame(height: 6)
                                Capsule()
                                    .fill(toneCol)
                                    .frame(width: max(10, geo.size.width * factor.strengthFraction), height: 6)
                            }
                        }
                        .frame(height: 6)

                        Text(factor.explanation)
                            .font(.caption)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    .padding(10)
                    .background(SleekBluePalette.crispIceBlue)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    func perfPill(_ label: String, _ pct: Double?) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            Text(pct.map { String(format: "%+.1f%%", $0) } ?? "N/A")
                .font(.caption.bold())
                .foregroundStyle((pct ?? 0) >= 0 ? SleekBluePalette.positiveGreen : SleekBluePalette.negativeRed)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(SleekBluePalette.softSkyTint)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    func scenarioRow(title: String, text: String, color: Color, icon: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(color)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption.bold())
                    .foregroundStyle(color)
                Text(text)
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
    }

    func toneColor(_ tone: FactorTone) -> Color {
        switch tone {
        case .supporting: return .green
        case .negativelyImpacting: return .red
        case .sideways: return .orange
        }
    }

    func verdictColor(_ verdict: String) -> Color {
        if verdict.contains("Uptrend") { return .green }
        if verdict.contains("Downtrend") || verdict.contains("Caution") || verdict.contains("Reduce") { return .red }
        return .orange
    }
}
