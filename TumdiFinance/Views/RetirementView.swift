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

    /// Liquid investments only from Overview tab (strictly excludes Pension & Real Estate / House)
    private var liquidPillars: [WealthPillar] {
        pillars.filter { pillar in
            let cat = pillar.category.lowercased()
            let name = pillar.name.lowercased()
            let isExcluded =
                cat.contains("pension") ||
                cat.contains("real estate") ||
                cat.contains("house") ||
                cat.contains("property") ||
                name.contains("pension") ||
                name.contains("riester") ||
                name.contains("bav") ||
                name.contains("real estate") ||
                name.contains("house") ||
                name.contains("home") ||
                name.contains("apartment")
            return !isExcluded
        }
    }

    private var currentLiquidInvestmentsEUR: Double {
        liquidPillars.reduce(0) { $0 + $1.currentValueEUR }
    }

    private var projectedLiquidInvestmentsEUR: Double {
        currentLiquidInvestmentsEUR * pow(1 + preReturnPct / 100.0, yearsToRetire)
    }

    /// STRICTLY Monthly Investments ONLY (excludes House Credit Principal per requirement)
    private var currentMonthlyInvestmentEUR: Double {
        let invCatIDs = Set(categories.filter { $0.isInvestmentCategory }.map { $0.id })
        return expenses
            .filter { invCatIDs.contains($0.categoryId) }
            .reduce(0) { $0 + $1.monthlyNormalizedAmountEUR }
    }

    private var inflatedMonthlyNeed: Double {
        monthlyNeedTodayEUR * pow(1 + inflationPct / 100.0, yearsToRetire)
    }

    private var requiredCorpusAtRetirement: Double {
        let r = postReturnPct / 100.0
        let g = inflationPct / 100.0
        let firstYearCF = inflatedMonthlyNeed * 12.0
        let n = yearsInRetirement
        if abs(r - g) < 0.0001 {
            return firstYearCF * n / (1 + r)
        }
        return firstYearCF * (1 - pow((1 + g) / (1 + r), n)) / (r - g) * (1 + r)
    }

    private var corpusNeededToday: Double {
        requiredCorpusAtRetirement / pow(1 + preReturnPct / 100.0, yearsToRetire)
    }

    private var lumpSumGapTodayEUR: Double {
        corpusNeededToday - currentLiquidInvestmentsEUR
    }

    private var remainingCorpusGapAtRetirementEUR: Double {
        max(0, requiredCorpusAtRetirement - projectedLiquidInvestmentsEUR)
    }

    private var requiredMonthlyContributionEUR: Double {
        if remainingCorpusGapAtRetirementEUR <= 0 { return 0 }
        let months = max(1.0, yearsToRetire * 12.0)
        let rm = (preReturnPct / 100.0) / 12.0
        if rm <= 0.00001 { return remainingCorpusGapAtRetirementEUR / months }
        return remainingCorpusGapAtRetirementEUR * rm / (pow(1 + rm, months) - 1)
    }

    private var monthlyGapEUR: Double {
        requiredMonthlyContributionEUR - currentMonthlyInvestmentEUR
    }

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
                            .font(.system(size: 32, weight: .bold, design: .rounded))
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

                    // 5. Scenario & Stress Simulator (placed after Interactive Assumptions)
                    scenarioStressCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .background(glassTheme.ambientGlassGradient.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle("Retirement Plan")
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
            .onChange(of: retirementAge) { _, _ in persistToActiveProfile() }
            .onChange(of: lifeExpectancy) { _, _ in persistToActiveProfile() }
            .onChange(of: monthlyNeedTodayEUR) { _, _ in persistToActiveProfile() }
            .onChange(of: preReturnPct) { _, _ in persistToActiveProfile() }
            .onChange(of: postReturnPct) { _, _ in persistToActiveProfile() }
            .onChange(of: inflationPct) { _, _ in persistToActiveProfile() }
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
    // MARK: - Scenario & Stress Simulator State (#2)
    @State private var selectedPreset: String = "Base"
    @State private var stressTestEnabled: Bool = false
    @State private var extraLumpSumTodayEUR: Double = 0

    // Effective rates after optional adverse stress shock:
    // - Pre-retirement return: -1.5% (floor 1.0%)
    // - Post-retirement return: -1.0% (floor 1.0%)
    // - Inflation rate: +1.5% (cap 8.0%)
    private var effectivePreReturnPct: Double {
        stressTestEnabled ? max(1.0, preReturnPct - 1.5) : preReturnPct
    }
    private var effectivePostReturnPct: Double {
        stressTestEnabled ? max(1.0, postReturnPct - 1.0) : postReturnPct
    }
    private var effectiveInflationPct: Double {
        stressTestEnabled ? min(8.0, inflationPct + 1.5) : inflationPct
    }
    private var effectiveLiquidEUR: Double {
        currentLiquidInvestmentsEUR + extraLumpSumTodayEUR
    }
    private var stressedInflatedNeed: Double {
        monthlyNeedTodayEUR * pow(1 + effectiveInflationPct / 100.0, yearsToRetire)
    }
    private var stressedCorpusAtRet: Double {
        let r = effectivePostReturnPct / 100.0
        let g = effectiveInflationPct / 100.0
        let cf = stressedInflatedNeed * 12.0
        let n = yearsInRetirement
        if abs(r - g) < 0.0001 { return cf * n / (1 + r) }
        return cf * (1 - pow((1 + g) / (1 + r), n)) / (r - g)
    }
    private var stressedProjectedLiquidEUR: Double {
        effectiveLiquidEUR * pow(1 + effectivePreReturnPct / 100.0, yearsToRetire)
    }
    private var stressedGapAtRetEUR: Double {
        max(0, stressedCorpusAtRet - stressedProjectedLiquidEUR)
    }
    private var stressedMonthlyNeededEUR: Double {
        let r = effectivePreReturnPct / 1200.0
        let n = yearsToRetire * 12.0
        guard n > 0 else { return stressedGapAtRetEUR }
        if r < 0.00001 { return stressedGapAtRetEUR / n }
        return stressedGapAtRetEUR * r / (pow(1 + r, n) - 1)
    }
    private var monthlyDeltaVsPlanEUR: Double {
        stressedMonthlyNeededEUR - requiredMonthlyContributionEUR
    }

    private func applyPreset(_ name: String, pre: Double, post: Double, inf: Double, resetStress: Bool = false) {
        selectedPreset = name
        preReturnPct = pre
        postReturnPct = post
        inflationPct = inf
        if resetStress {
            stressTestEnabled = false
        }
    }

    @ViewBuilder
    private func presetButton(_ title: String, key: String, pre: Double, post: Double, inf: Double, resetStress: Bool = false) -> some View {
        let isSelected = (selectedPreset == key)
        Button {
            applyPreset(key, pre: pre, post: post, inf: inf, resetStress: resetStress)
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(isSelected ? SleekBluePalette.softSkyTint : SleekBluePalette.darkBlueInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    isSelected ? SleekBluePalette.darkBlueInk : SleekBluePalette.softSkyTint,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .stroke(isSelected ? SleekBluePalette.darkBlueInk : SleekBluePalette.borderBlue, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private var scenarioStressCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Scenario & Stress Simulator")
                        .font(.headline.bold())
                    Text(stressTestEnabled
                         ? "Stress ON: Pre \(String(format: "%.1f%%", effectivePreReturnPct)) • Post \(String(format: "%.1f%%", effectivePostReturnPct)) • Inf \(String(format: "%.2f%%", effectiveInflationPct))"
                         : "Active (\(selectedPreset)): Pre \(String(format: "%.1f%%", preReturnPct)) • Post \(String(format: "%.1f%%", postReturnPct)) • Inf \(String(format: "%.2f%%", inflationPct))")
                        .font(.caption)
                        .foregroundStyle(stressTestEnabled ? AppTheme.warmAmber : .secondary)
                        .monospacedDigit()
                }
                Spacer()
                Toggle("Stress", isOn: $stressTestEnabled)
                    .labelsHidden()
                    .tint(AppTheme.warmAmber)
            }

            HStack(spacing: 8) {
                presetButton("Base", key: "Base", pre: 6.0, post: 5.0, inf: 3.0, resetStress: true)
                presetButton("Conservative", key: "Conservative", pre: 4.5, post: 3.5, inf: 3.5)
                presetButton("Growth", key: "Growth", pre: 7.5, post: 5.5, inf: 2.5)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("One-Time Lump Sum Today")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(MoneyFormatter.format(extraLumpSumTodayEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                        .font(.caption.bold())
                        .foregroundStyle(glassTheme.mainColor)
                        .monospacedDigit()
                }
                Slider(value: $extraLumpSumTodayEUR, in: 0...100000, step: 1000)
                    .tint(glassTheme.mainColor)
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(stressTestEnabled ? "Stressed Monthly Need" : "Scenario Monthly Need")
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                    Text(MoneyFormatter.format(stressedMonthlyNeededEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0) + "/mo")
                        .font(.subheadline.bold())
                        .foregroundStyle(stressTestEnabled ? AppTheme.warmAmber : glassTheme.mainColor)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .glassInset(theme: glassTheme, cornerRadius: 12)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Corpus Gap @ Ret.")
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                    Text(MoneyFormatter.format(stressedGapAtRetEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                        .font(.subheadline.bold())
                        .foregroundStyle(SleekBluePalette.darkBlueInk)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .glassInset(theme: glassTheme, cornerRadius: 12)
            }

            HStack {
                Text("Plan Monthly Need: \(MoneyFormatter.format(requiredMonthlyContributionEUR, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))/mo")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                    .monospacedDigit()
                Spacer()
                let deltaSign = monthlyDeltaVsPlanEUR >= 0 ? "+" : "-"
                Text("Delta: \(deltaSign)\(MoneyFormatter.format(abs(monthlyDeltaVsPlanEUR), currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))/mo")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(monthlyDeltaVsPlanEUR > 0 ? AppTheme.warmAmber : SleekBluePalette.positiveGreen)
                    .monospacedDigit()
            }

            Text("Stress shock shifts pre-return -1.5% (min 1%), post-return -1.0% (min 1%), and inflation +1.5% (max 8%).")
                .font(.caption2)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
        }
        .padding(18)
        .glassPanel(theme: glassTheme, cornerRadius: 24)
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
