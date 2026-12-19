import SwiftUI

struct RetirementView: View {
    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String

    @State private var currentAge: Double = 42
    @State private var retirementAge: Double = 45
    @State private var lifeExpectancy: Double = 99
    @State private var monthlyNeedTodayEUR: Double = 2500
    @State private var preReturnPct: Double = 6.0
    @State private var postReturnPct: Double = 5.0
    @State private var inflationPct: Double = 3.0

    private var currency: AppCurrency { AppCurrency(rawValue: currencyRaw) ?? .eur }
    private var yearsToRetire: Double { max(0, retirementAge - currentAge) }
    private var yearsInRetirement: Double { max(1, lifeExpectancy - retirementAge) }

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
        return firstYearCF * (1 - pow((1 + g) / (1 + r), n)) / (r - g)
    }

    private var corpusNeededToday: Double {
        requiredCorpusAtRetirement / pow(1 + preReturnPct / 100.0, yearsToRetire)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Required Retirement Corpus") {
                    LabeledContent("Inflated Monthly Need (Age \(Int(retirementAge)))") {
                        Text(MoneyFormatter.format(inflatedMonthlyNeed, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                            .font(.headline.bold()).monospacedDigit()
                    }
                    LabeledContent("Corpus Needed at Age \(Int(retirementAge))") {
                        Text(MoneyFormatter.format(requiredCorpusAtRetirement, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                            .font(.title3.bold()).foregroundStyle(.blue).monospacedDigit()
                    }
                    LabeledContent("Equivalent Lump Sum Today") {
                        Text(MoneyFormatter.format(corpusNeededToday, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                            .font(.headline).foregroundStyle(.green).monospacedDigit()
                    }
                }

                Section("Interactive Assumptions") {
                    SliderRow(label: "Retirement Age", value: $retirementAge, range: 43...67, step: 1, unit: "yrs")
                    SliderRow(label: "Life Expectancy", value: $lifeExpectancy, range: 75...105, step: 1, unit: "yrs")
                    SliderRow(label: "Today's Monthly Need", value: $monthlyNeedTodayEUR, range: 1500...10000, step: 100, unit: "€")
                    SliderRow(label: "Pre-Retirement Return", value: $preReturnPct, range: 3...10, step: 0.5, unit: "%")
                    SliderRow(label: "Post-Retirement Return", value: $postReturnPct, range: 2...8, step: 0.5, unit: "%")
                    SliderRow(label: "Inflation Rate", value: $inflationPct, range: 1...6, step: 0.25, unit: "%")
                }
            }
            .navigationTitle("Retirement Plan")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { CurrencyToggleButton(currencyRaw: $currencyRaw) }
            }
        }
    }
}

struct SliderRow: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text(step < 1 ? String(format: "%.2f %@", value, unit) : String(format: "%.0f %@", value, unit))
                    .font(.subheadline.bold())
                    .monospacedDigit()
            }
            Slider(value: $value, in: range, step: step)
        }
    }
}
