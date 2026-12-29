import SwiftUI

/// Replays a historical crash against the user's own retirement plan.
struct CrashSimulatorCard: View {
    let plan: RetirementPlan
    let liquidEUR: Double
    let preReturnPct: Double
    let currency: AppCurrency
    let eurToInr: Double

    @State private var crash: MarketCrash = CrashHistory.all.first { $0.id == "2007" } ?? CrashHistory.all[0]
    @State private var timing: CrashTiming = .today
    @State private var sharesPct: Double = 100

    private func money(_ eur: Double) -> String {
        MoneyFormatter.format(eur, currency: currency, eurToInr: eurToInr, decimals: 0)
    }

    private var impact: CrashImpact {
        CrashHistory.impact(
            of: crash, timing: timing, sharesPct: sharesPct, liquidEUR: liquidEUR,
            requiredCorpusEUR: plan.requiredCorpusEUR, yearsToRetire: plan.yearsToRetire,
            preReturnPct: preReturnPct)
    }

    var body: some View {
        let result = impact
        let extra = result.requiredMonthlyEUR - plan.requiredMonthlyEUR

        VStack(alignment: .leading, spacing: 12) {
            Text("Market Crash Simulator")
                .font(.headline)
            Text("What if a crash from the past 50 years happened to you?")
                .font(.footnote)
                .foregroundStyle(SleekBluePalette.navyMutedInk)

            Picker("Crash", selection: $crash) {
                ForEach(CrashHistory.all) { item in
                    Text("\(item.name), −\(String(format: "%.0f", item.dropPct))%").tag(item)
                }
            }
            .pickerStyle(.menu)

            Text("Fell for \(crash.monthsDown) months, then took \(crash.monthsToRecover) months to get back.")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)

            Picker("When", selection: $timing) {
                ForEach(CrashTiming.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 4) {
                Text("Share of your liquid investments in stocks: \(Int(sharesPct))%")
                    .font(.caption)
                Slider(value: $sharesPct, in: 0...100, step: 5)
                    .accessibilityLabel("Share in stocks")
            }

            Divider()
            ValueRow(title: "At the lowest point", value: money(result.lowestValueEUR),
                     valueColor: SleekBluePalette.negativeRed)
            ValueRow(title: "Value when you retire", value: money(result.valueAtRetirementEUR))
            ValueRow(title: "Goal covered",
                     subtitle: String(format: "%.0f%% without a crash", plan.coveredPct),
                     value: String(format: "%.0f%%", result.coveredPct))
            ValueRow(title: "Monthly investing needed",
                     subtitle: extra > 0.5 ? "\(money(extra)) more than without a crash" : "No change",
                     value: money(result.requiredMonthlyEUR))

            if timing == .today && !result.recoveredByRetirement {
                Text("History needed longer to recover than you have until retirement.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(SleekBluePalette.negativeRed)
            }
            Text("Uses S&P 500 price falls in US dollars, without dividends or currency effects. Future crashes can be deeper and last longer.")
                .font(.caption2)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
        }
        .card()
    }
}
