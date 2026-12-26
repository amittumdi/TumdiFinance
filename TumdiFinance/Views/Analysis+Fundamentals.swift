import SwiftUI
import SwiftData
import Charts

extension AnalysisAIView {
    // MARK: - 3D. Fundamental, Valuation, Policy & Peer Competitor Analysis
    var fundamentalAnalysisCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Fundamental & Policy Analysis", systemImage: "building.2.fill")
                        .font(.headline)
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    if let dive = deepDiveReport {
                        Text(dive.dataSourceLabel)
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                }
                Spacer()
                if let fund = fundamentalReport {
                    Text(fund.valuationStance)
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(SleekBluePalette.softSkyTint, in: Capsule())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                }
            }

            if !activeCandles.isEmpty, let firstD = activeCandles.first?.date, let lastD = activeCandles.last?.date {
                let df = DateFormatter()
                let _ = (df.dateStyle = .medium, df.timeStyle = .none)
                Text("Loaded history for \(selectedTicker): \(activeCandles.count) pts (\(df.string(from: firstD)) -> \(df.string(from: lastD)))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }

            if let dive = deepDiveReport, let fund = fundamentalReport {
                HStack(spacing: 8) {
                    scorePill("Price Trend Score", "\(fund.earningsQualityScore)/100")
                    scorePill("Macro Resil.", "\(fund.macroResilienceScore)/100")
                    scorePill("Policy Shield", "\(fund.policyExposureScore)/100")
                }

                Picker("Comparison Window", selection: $comparisonWindow) {
                    ForEach(ComparisonWindow.allCases) { w in
                        Text(w.title).tag(w)
                    }
                }
                .pickerStyle(.segmented)



                // Green / Amber / Red Fundamental Metric Tiles
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(dive.metrics) { tile in
                        let col = indicatorColor(tile.tone)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Circle()
                                    .fill(col)
                                    .frame(width: 8, height: 8)
                                Text(tile.label)
                                    .font(.caption2.bold())
                                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                                    .lineLimit(1)
                            }
                            Text(tile.value)
                                .font(.caption.bold())
                                .foregroundStyle(SleekBluePalette.darkBlueInk)
                                .monospacedDigit()
                            Text(tile.badgeText)
                                .font(.system(.caption2, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(col.opacity(0.14), in: Capsule())
                                .foregroundStyle(col)
                            Text(tile.explanation)
                                .font(.system(.caption2))
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(SleekBluePalette.crispIceBlue)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(col.opacity(0.35), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }

                // Peer / Competitor Comparison Block
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Competitor & Peer Check: \(dive.targetSymbol) vs. \(dive.peerName)")
                            .font(.caption.bold())
                            .foregroundStyle(SleekBluePalette.darkBlueInk)
                    }

                    ForEach(dive.peerRows) { row in
                        let tCol = indicatorColor(row.targetTone)
                        let pCol = indicatorColor(row.peerTone)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(row.metric)
                                    .font(.caption.bold())
                                    .foregroundStyle(SleekBluePalette.darkBlueInk)
                                Spacer()
                                Text("\(dive.targetSymbol): \(row.targetValue)")
                                    .font(.system(.caption2, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(tCol.opacity(0.14), in: Capsule())
                                    .foregroundStyle(tCol)
                                    .monospacedDigit()
                                Text("\(dive.peerSymbol): \(row.peerValue)")
                                    .font(.system(.caption2, weight: .semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(pCol.opacity(0.14), in: Capsule())
                                    .foregroundStyle(pCol)
                                    .monospacedDigit()
                            }
                            Text(row.insight)
                                .font(.caption2)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                        .padding(8)
                        .background(SleekBluePalette.pureWhite)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 0.8))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                .padding(10)
                .background(SleekBluePalette.crispIceBlue)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Key Fundamental & Macro Supports")
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    ForEach(fund.keyStrengths, id: \.self) { item in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                                .font(.caption)
                                .foregroundStyle(SleekBluePalette.positiveGreen)
                                .padding(.top, 1)
                            Text(item)
                                .font(.caption)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Key Risks, Rates & Policy Watchpoints")
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    ForEach(fund.keyRisks, id: \.self) { item in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .padding(.top, 1)
                            Text(item)
                                .font(.caption)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(dive.headlineSummary)
                        .font(.caption.bold())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                    Text(dive.policyAndMacroTakeaway)
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SleekBluePalette.crispIceBlue)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Text(isLoading ? "Evaluating fundamentals, competitor comparison & policy exposure…" : "Pull down to load fundamental analysis.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    func scorePill(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
                .lineLimit(1)
            Text(value)
                .font(.caption.bold())
                .foregroundStyle(SleekBluePalette.darkBlueInk)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .background(SleekBluePalette.crispIceBlue)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    func metricBox(_ title: String, _ value: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            Text(value)
                .font(.caption.bold())
                .foregroundStyle(SleekBluePalette.darkBlueInk)
                .monospacedDigit()
            Text(subtitle)
                .font(.system(.caption2, weight: .medium))
                .foregroundStyle(SleekBluePalette.royalBlue)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(SleekBluePalette.crispIceBlue)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
