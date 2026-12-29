import SwiftUI
import SwiftData

struct RetirementView: View {
    @Query(sort: \CategoryDefinition.sortOrder) private var allCategories: [CategoryDefinition]
    @Query(sort: \ExpenseItem.title) private var allExpenses: [ExpenseItem]
    @Query(sort: \WealthPillar.currentValueEUR, order: .reverse) private var allPillars: [WealthPillar]
    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]

    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var colorScheme
    private var glassTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 4)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String
    @Binding var activeProfileID: String
    @State private var retirementAge: Double = 55
    @State private var lifeExpectancy: Double = 99
    @State private var monthlyNeedTodayEUR: Double = 2500
    @State private var preReturnPct: Double = 6.0
    @State private var postReturnPct: Double = 5.0
    @State private var inflationPct: Double = 3.0
    @State private var loadedProfileID: UUID?


    private var currentProfileId: UUID {
        activeProfile?.id ?? LaunchDummySeedData.unownedID
    }
    private var categories: [CategoryDefinition] { allCategories.filter { $0.profileId == currentProfileId } }
    private var expenses: [ExpenseItem] { allExpenses.filter { $0.profileId == currentProfileId } }
    private var pillars: [WealthPillar] { allPillars.filter { $0.profileId == currentProfileId } }
    private var sampleRetirementCount: Int {
        pillars.filter { $0.isSampleData }.count + expenses.filter { $0.isSampleData }.count
    }

    private var currency: AppCurrency { AppCurrency(rawValue: currencyRaw) ?? .eur }

    private var activeProfile: UserProfile? {
        if let uuid = UUID(uuidString: activeProfileID),
           let match = profiles.first(where: { $0.id == uuid }) {
            return match
        }
        return profiles.first
    }

    private var fixedCurrentAge: Int {
        activeProfile?.currentAge ?? 35
    }

    private var maxRetirementAge: Double {
        let official = activeProfile?.officialRetirementAge ?? 67
        return Double(max(fixedCurrentAge, official))
    }

    private var yearsToRetire: Double { max(0, retirementAge - Double(fixedCurrentAge)) }
    private var yearsInRetirement: Double { max(1, lifeExpectancy - retirementAge) }

    private var liquidPillars: [WealthPillar] {
        pillars.filter { BudgetTotals.isLiquid(name: $0.name, category: $0.category) }
    }

    private var currentLiquidInvestmentsEUR: Double {
        BudgetTotals(pillars: pillars).liquidWealthEUR
    }

    private var projectedLiquidInvestmentsEUR: Double { plan.projectedLiquidEUR }

    private var plan: RetirementPlan {
        RetirementPlan(
            currentAge: fixedCurrentAge, retirementAge: retirementAge, lifeExpectancy: lifeExpectancy,
            monthlyNeedTodayEUR: monthlyNeedTodayEUR, preReturnPct: preReturnPct,
            postReturnPct: postReturnPct, inflationPct: inflationPct,
            liquidEUR: currentLiquidInvestmentsEUR, monthlyInvestmentEUR: currentMonthlyInvestmentEUR)
    }

    /// Planned monthly investments only; mortgage principal is excluded by requirement.
    private var currentMonthlyInvestmentEUR: Double {
        BudgetTotals(expenses: expenses, categories: categories).plannedInvestmentsEUR
    }

    private var inflatedMonthlyNeed: Double {
        monthlyNeedTodayEUR * pow(1 + inflationPct / 100.0, yearsToRetire)
    }

    private var requiredCorpusAtRetirement: Double { plan.requiredCorpusEUR }

    private var corpusNeededToday: Double {
        requiredCorpusAtRetirement / pow(1 + preReturnPct / 100.0, yearsToRetire)
    }

    private var lumpSumGapTodayEUR: Double {
        corpusNeededToday - currentLiquidInvestmentsEUR
    }

    private var remainingCorpusGapAtRetirementEUR: Double {
        max(0, requiredCorpusAtRetirement - projectedLiquidInvestmentsEUR)
    }

    private var requiredMonthlyContributionEUR: Double { plan.requiredMonthlyEUR }

    private var monthlyGapEUR: Double { plan.monthlyGapEUR }

    private func loadFromActiveProfile() {
        guard let p = activeProfile else { return }
        loadedProfileID = p.id
        let minRet = Double(fixedCurrentAge)
        let maxRet = maxRetirementAge
        retirementAge = min(max(p.retirementAge, minRet), maxRet)
        lifeExpectancy = p.lifeExpectancy
        monthlyNeedTodayEUR = p.monthlyNeedTodayEUR
        preReturnPct = p.preReturnPct
        postReturnPct = p.postReturnPct
        inflationPct = p.inflationPct
    }

    private func persistToActiveProfile() {
        guard let p = activeProfile, loadedProfileID == p.id else { return }
        p.retirementAge = retirementAge
        p.lifeExpectancy = lifeExpectancy
        p.monthlyNeedTodayEUR = monthlyNeedTodayEUR
        p.preReturnPct = preReturnPct
        p.postReturnPct = postReturnPct
        p.inflationPct = inflationPct
        try? context.save()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    SampleDataWarningBanner(sampleCount: sampleRetirementCount)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Retire at \(Int(retirementAge))")
                            .font(.subheadline.weight(.bold))
                        Text(String(format: "%.0f%% covered", plan.coveredPct))
                            .font(.system(.largeTitle, weight: .bold))
                        SegmentBar(segments: [
                            BarSegment(value: plan.coveredPct, color: SleekBluePalette.positiveGreen),
                            BarSegment(value: 100 - plan.coveredPct, color: SleekBluePalette.borderBlue)
                        ])
                        Text("Your current investments grow to \(MoneyFormatter.format(projectedLiquidInvestmentsEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0)) of the \(MoneyFormatter.format(requiredCorpusAtRetirement, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0)) needed.")
                            .font(.footnote)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    .card()

                    // 1. Hero Retirement Target Card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(AppTheme.warmAmber)
                                .frame(width: 7, height: 7)
                            Text("CORPUS NEEDED AT AGE \(Int(retirementAge))")
                                .font(.caption2.weight(.bold))
                                .tracking(0.8)
                                .foregroundStyle(glassTheme.heroSecondaryInk)
                            Spacer()
                            if let name = activeProfile?.name, !name.isEmpty {
                                Text(name)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(glassTheme.heroSecondaryInk)
                            }
                        }

                        Text(MoneyFormatter.format(requiredCorpusAtRetirement, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .foregroundStyle(glassTheme.heroPrimaryInk)
                            .monospacedDigit()

                        Divider().overlay(glassTheme.heroDividerColor)

                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Inflated Monthly Need")
                                    .font(.caption2)
                                    .foregroundStyle(glassTheme.heroSecondaryInk)
                                Text(MoneyFormatter.format(inflatedMonthlyNeed, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(AppTheme.warmAmber)
                                    .monospacedDigit()
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 3) {
                                Text("Lump Sum Needed Today")
                                    .font(.caption2)
                                    .foregroundStyle(glassTheme.heroSecondaryInk)
                                Text(MoneyFormatter.format(corpusNeededToday, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(Color(hex: "#059669") ?? .green)
                                    .monospacedDigit()
                            }
                        }
                    }
                    .padding(18)
                    .glassHero(theme: glassTheme, cornerRadius: 24)

                    // 3. Monthly Investment vs. Retirement Goal Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Monthly Investment vs. Retirement Goal")
                            .font(.headline.bold())

                        metricRow(
                            title: "Required Monthly Investment",
                            value: MoneyFormatter.format(requiredMonthlyContributionEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0),
                            color: .primary
                        )
                        metricRow(
                            title: "Your Current Monthly Investing",
                            value: MoneyFormatter.format(currentMonthlyInvestmentEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0),
                            color: SleekBluePalette.positiveGreen
                        )
                        metricRow(
                            title: monthlyGapEUR > 0 ? "Extra Needed / Month" : "Monthly Surplus",
                            value: MoneyFormatter.format(abs(monthlyGapEUR), currency: currency, eurToInr: marketService.eurInrRate, decimals: 0),
                            color: monthlyGapEUR > 0 ? AppTheme.warmAmber : SleekBluePalette.positiveGreen
                        )
                        Text("Includes strictly the sum of Monthly Investments (excludes House Credit principal).")
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    .padding(16)
                    .glassPanel(theme: glassTheme, cornerRadius: 22)

                    // 2. Today's Liquid Comparison Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Today's Liquid Comparison")
                            .font(.headline.bold())

                        metricRow(
                            title: "Equivalent Lump Sum Today",
                            value: MoneyFormatter.format(corpusNeededToday, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0),
                            color: .primary
                        )
                        metricRow(
                            title: "Current Liquid Investments",
                            value: MoneyFormatter.format(currentLiquidInvestmentsEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0),
                            color: AppTheme.slateBlue
                        )
                        metricRow(
                            title: lumpSumGapTodayEUR > 0 ? "Lump Sum Gap Today" : "Lump Sum Surplus Today",
                            value: MoneyFormatter.format(abs(lumpSumGapTodayEUR), currency: currency, eurToInr: marketService.eurInrRate, decimals: 0),
                            color: lumpSumGapTodayEUR > 0 ? AppTheme.warmAmber : SleekBluePalette.positiveGreen
                        )

                        Text("Compares lump sum needed today against liquid investments from Overview (ETFs, stocks, cash/gold). Excludes Pensions and Real Estate / House value.")
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    .padding(16)
                    .glassPanel(theme: glassTheme, cornerRadius: 22)

                    // 4. Interactive Assumptions Card
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Interactive Assumptions")
                            .font(.headline.bold())

                        // Fixed read-only Current Age from active profile
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Current Age (from Profile)")
                                    .font(.subheadline.weight(.medium))
                                if activeProfile?.birthYear == nil {
                                    Text("Set Birth Year in Profile to personalize")
                                        .font(.caption2)
                                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                                }
                            }
                            Spacer()
                            Text("\(fixedCurrentAge) yrs")
                                .font(.subheadline.bold())
                                .foregroundStyle(glassTheme.mainColor)
                                .monospacedDigit()
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(glassTheme.accentBadgeBg, in: Capsule())
                        }

                        HStack(spacing: 8) {
                            presetButton("Base", pre: 6.0, post: 5.0, inf: 3.0)
                            presetButton("Conservative", pre: 4.5, post: 3.5, inf: 3.5)
                            presetButton("Growth", pre: 7.5, post: 5.5, inf: 2.5)
                        }

                        SliderRow(
                            label: "Retirement Age",
                            value: $retirementAge,
                            range: Double(fixedCurrentAge)...max(maxRetirementAge, Double(fixedCurrentAge) + 1),
                            step: 1,
                            unit: "yrs"
                        )
                        SliderRow(label: "Life Expectancy", value: $lifeExpectancy, range: 75...105, step: 1, unit: "yrs")
                        SliderRow(label: "Today's Monthly Need", value: $monthlyNeedTodayEUR, range: 1500...10000, step: 100, unit: "€")
                        SliderRow(label: "Pre-Retirement Return", value: $preReturnPct, range: 3...10, step: 0.5, unit: "%")
                        SliderRow(label: "Post-Retirement Return", value: $postReturnPct, range: 2...8, step: 0.5, unit: "%")
                        SliderRow(label: "Inflation Rate", value: $inflationPct, range: 1...6, step: 0.25, unit: "%")
                    }
                    .padding(16)
                    .glassPanel(theme: glassTheme, cornerRadius: 22)

                    CrashSimulatorCard(
                        plan: plan,
                        liquidEUR: currentLiquidInvestmentsEUR,
                        preReturnPct: preReturnPct,
                        currency: currency,
                        eurToInr: marketService.eurInrRate
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(glassTheme.ambientGlassGradient.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.large)
            .navigationTitle("Plan")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ProfileToolbarButton(activeProfileID: $activeProfileID)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    CurrencyToggleButton(currencyRaw: $currencyRaw)
                }
            }
            .onAppear {
                loadFromActiveProfile()
            }
            .onChange(of: activeProfileID) { _, _ in
                loadFromActiveProfile()
            }
            .onChange(of: activeProfile?.birthYear) { _, _ in
                if retirementAge < Double(fixedCurrentAge) {
                    retirementAge = Double(fixedCurrentAge)
                }
                persistToActiveProfile()
            }
            .onChange(of: activeProfile?.officialRetirementAge) { _, _ in
                if retirementAge > maxRetirementAge {
                    retirementAge = maxRetirementAge
                }
                persistToActiveProfile()
            }
            // Save once the sliders rest, not on every drag step.
            .task(id: [retirementAge, lifeExpectancy, monthlyNeedTodayEUR, preReturnPct, postReturnPct, inflationPct]) {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard !Task.isCancelled else { return }
                persistToActiveProfile()
            }
            .onDisappear { persistToActiveProfile() }
        }
    }

    private func metricRow(title: String, value: String, color: Color) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            Spacer()
            Text(value)
                .font(.subheadline.bold())
                .foregroundStyle(color)
                .monospacedDigit()
        }
        .padding(.vertical, 4)
    }

    /// A preset counts as selected only while the sliders still match it.
    private func presetButton(_ title: String, pre: Double, post: Double, inf: Double) -> some View {
        let isSelected = preReturnPct == pre && postReturnPct == post && inflationPct == inf
        return Button {
            preReturnPct = pre
            postReturnPct = post
            inflationPct = inf
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(isSelected ? SleekBluePalette.softSkyTint : SleekBluePalette.darkBlueInk)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(isSelected ? SleekBluePalette.darkBlueInk : SleekBluePalette.softSkyTint, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct SliderRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String

    private var sliderTheme: GlassThemeEngine {
        let spec = GlassTabSpec.spec(forTab: 4)
        return GlassThemeEngine(mainHex: spec.mainHex, gradientBgHex: spec.gradientBgHex, colorScheme: colorScheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(step < 1 ? String(format: "%.2f %@", value, unit) : String(format: "%.0f %@", value, unit))
                    .font(.subheadline.bold())
                    .foregroundStyle(AppTheme.slateBlue)
                    .monospacedDigit()
            }
            Slider(value: $value, in: range, step: step)
                .tint(sliderTheme.mainColor)
        }
    }
}
