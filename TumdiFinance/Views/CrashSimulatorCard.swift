import SwiftUI

/// Replays a historical crash against the user's own retirement plan, in three steps and one answer.
struct CrashSimulatorCard: View {
    let plan: RetirementPlan
    let liquidEUR: Double
    let preReturnPct: Double
    let currency: AppCurrency
    let eurToInr: Double

    @State private var crashID = "2007"
    @State private var timing: CrashTiming = .today
    @State private var sharesPct: Double = 100

    private var crash: MarketCrash {
        CrashHistory.all.first { $0.id == crashID } ?? CrashHistory.all[0]
    }

    private func money(_ eur: Double) -> String {
        MoneyFormatter.format(eur, currency: currency, eurToInr: eurToInr, decimals: 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Could your plan survive a crash?")
                    .font(.headline)
                Text("Pick a real one and see what it would do to your money.")
                    .font(.footnote)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }

            if liquidEUR <= 0 {
                Text("Add your investments under Home to try this.")
                    .font(.footnote.weight(.semibold))
            } else {
                crashStep
                timingStep
                sharesStep
                Divider()
                answer
                Text("Based on S&P 500 price falls in US dollars, without dividends or currency effects. A future crash can be deeper and longer.")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
            }
        }
        .card()
    }

    // MARK: Steps

    private func title(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.bold))
    }

    private var crashStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            title("1. Which crash?")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CrashHistory.all) { item in
                        choice(isSelected: item.id == crashID) {
                            crashID = item.id
                        } label: {
                            VStack(spacing: 2) {
                                Text(item.id).font(.subheadline.weight(.bold))
                                Text("−\(Int(item.dropPct.rounded()))%").font(.caption)
                            }
                            .frame(width: 60)
                        }
                        .accessibilityLabel("\(item.name), down \(Int(item.dropPct.rounded())) percent")
                    }
                }
            }
            Text("\(crash.name): fell for \(duration(crash.monthsDown)), then needed \(duration(crash.monthsToRecover)) to get back.")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            SegmentBar(segments: [
                BarSegment(value: Double(crash.monthsDown), color: SleekBluePalette.negativeRed),
                BarSegment(value: Double(crash.monthsToRecover), color: AppTheme.warmAmber)
            ], height: 8)
            HStack {
                Text("Falling").foregroundStyle(SleekBluePalette.negativeRed)
                Spacer()
                Text("Recovering").foregroundStyle(AppTheme.bronze)
            }
            .font(.caption2.weight(.semibold))
        }
    }

    private var timingStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            title("2. When does it hit?")
            HStack(spacing: 8) {
                choice(isSelected: timing == .today) {
                    timing = .today
                } label: {
                    Text("Today").frame(maxWidth: .infinity)
                }
                choice(isSelected: timing == .atRetirement) {
                    timing = .atRetirement
                } label: {
                    Text("Just as I retire").frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var sharesStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            title("3. How much of your money is in shares?")
            HStack(spacing: 8) {
                ForEach([25.0, 50.0, 75.0, 100.0], id: \.self) { value in
                    choice(isSelected: sharesPct == value) {
                        sharesPct = value
                    } label: {
                        Text("\(Int(value))%").frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private func choice<Label: View>(
        isSelected: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> Label
    ) -> some View {
        Button(action: action) {
            label()
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 6)
                .frame(minHeight: 44)
                .foregroundStyle(isSelected ? SleekBluePalette.crispIceBlue : SleekBluePalette.darkBlueInk)
                .background(isSelected ? SleekBluePalette.royalBlue : SleekBluePalette.softSkyTint,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func duration(_ months: Int) -> String {
        if months < 24 { return months == 1 ? "1 month" : "\(months) months" }
        return String(format: "%.1f years", Double(months) / 12)
    }

    // MARK: Answer

    private var answer: some View {
        let result = CrashHistory.impact(
            of: crash, timing: timing, sharesPct: sharesPct, liquidEUR: liquidEUR,
            requiredCorpusEUR: plan.requiredCorpusEUR, yearsToRetire: plan.yearsToRetire,
            preReturnPct: preReturnPct)
        let before = timing == .today ? liquidEUR : plan.projectedLiquidEUR
        let extra = result.requiredMonthlyEUR - plan.requiredMonthlyEUR
        let reachesGoal = result.valueAtRetirementEUR >= plan.requiredCorpusEUR
        let good = reachesGoal || extra <= 0.5
        let largest = max(plan.projectedLiquidEUR, result.valueAtRetirementEUR, 1)

        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(timing == .today ? "At the worst point, your money today" : "At the worst point, your money at retirement")
                    .font(.footnote)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                Text("\(money(before)) → \(money(result.lowestValueEUR))")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("When you retire you would have").font(.footnote.weight(.semibold))
                comparisonBar("Without crash", plan.projectedLiquidEUR, largest, SleekBluePalette.positiveGreen)
                comparisonBar("With crash", result.valueAtRetirementEUR, largest, SleekBluePalette.negativeRed)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(reachesGoal ? "You would still reach your goal."
                     : good ? "Your monthly investing would not need to change."
                     : "Invest \(money(extra)) more each month to make up for it.")
                    .font(.subheadline.weight(.bold))
                if !good {
                    Text("That is \(money(result.requiredMonthlyEUR)) a month instead of \(money(plan.requiredMonthlyEUR)).")
                        .font(.caption)
                }
                if timing == .today && !result.recoveredByRetirement {
                    Text("This crash took longer to recover than you have until retirement.")
                        .font(.caption.weight(.semibold))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((good ? SleekBluePalette.positiveGreen : SleekBluePalette.negativeRed).opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func comparisonBar(_ label: String, _ value: Double, _ largest: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label)
                Spacer()
                Text(money(value)).fontWeight(.semibold).monospacedDigit()
            }
            .font(.caption)
            SegmentBar(segments: [
                BarSegment(value: value, color: color),
                BarSegment(value: max(0, largest - value), color: .clear)
            ], height: 12)
        }
        .accessibilityElement(children: .combine)
    }
}
