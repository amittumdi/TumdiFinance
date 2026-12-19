import SwiftUI
import SwiftData
import Charts

struct OverviewView: View {
    @Query private var incomes: [IncomeItem]
    @Query(sort: \CategoryDefinition.sortOrder) private var categories: [CategoryDefinition]
    @Query private var expenses: [ExpenseItem]
    @Query private var loans: [LoanItem]
    @Query private var pillars: [WealthPillar]

    @ObservedObject var marketService: MarketDataService
    @Binding var currencyRaw: String

    private var currency: AppCurrency { AppCurrency(rawValue: currencyRaw) ?? .eur }
    private var totalIncome: Double { incomes.reduce(0) { $0 + $1.monthlyAmountEUR } }
    private var totalOutflow: Double { expenses.reduce(0) { $0 + $1.monthlyAmountEUR } }

    private var investmentCategoryIds: Set<UUID> {
        Set(categories.filter { $0.isInvestmentCategory }.map { $0.id })
    }

    private var investmentTotal: Double {
        expenses
            .filter { investmentCategoryIds.contains($0.categoryId) }
            .reduce(0) { $0 + $1.monthlyAmountEUR }
    }

    private var totalDebt: Double { loans.reduce(0) { $0 + $1.currentRemainingBalanceEUR } }
    private var totalWealth: Double { pillars.reduce(0) { $0 + $1.currentValueEUR } }
    private var savingsRate: Double { totalIncome > 0 ? (investmentTotal / totalIncome) * 100 : 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Hero Net Worth Card
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Total Gross Wealth")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(MoneyFormatter.format(totalWealth, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        HStack(spacing: 16) {
                            Label("Debt: \(MoneyFormatter.format(totalDebt, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))", systemImage: "arrow.down.right.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                            Label(String(format: "Savings Rate: %.1f%%", savingsRate), systemImage: "leaf.fill")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))

                    // Monthly Cashflow Summary Pills
                    HStack(spacing: 12) {
                        MetricCard(
                            title: "Monthly Income",
                            value: MoneyFormatter.format(totalIncome, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0),
                            icon: "arrow.down.left",
                            color: .green
                        )
                        MetricCard(
                            title: "Monthly Outflow",
                            value: MoneyFormatter.format(totalOutflow, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0),
                            icon: "arrow.up.right",
                            color: totalOutflow > totalIncome ? .red : .blue
                        )
                    }

                    // Wealth Allocation Donut Chart
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Wealth Allocation")
                            .font(.headline)
                        Chart(pillars) { pillar in
                            SectorMark(
                                angle: .value("Value", pillar.currentValueEUR),
                                innerRadius: .ratio(0.62),
                                angularInset: 2
                            )
                            .foregroundStyle(by: .value("Category", pillar.category))
                            .cornerRadius(6)
                        }
                        .frame(height: 220)
                        .chartLegend(position: .bottom, spacing: 12)
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))

                    // Dynamic Expense Breakdown Bars using CategoryDefinition
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Monthly Outflow Mix")
                            .font(.headline)
                        ForEach(categories) { cat in
                            let catSum = expenses
                                .filter { $0.categoryId == cat.id }
                                .reduce(0) { $0 + $1.monthlyAmountEUR }
                            let share = totalOutflow > 0 ? catSum / totalOutflow : 0
                            VStack(spacing: 4) {
                                HStack {
                                    Label(cat.name, systemImage: cat.symbolName)
                                        .font(.subheadline)
                                        .foregroundStyle(cat.swiftUIColor)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(MoneyFormatter.format(catSum, currency: currency, eurToInr: marketService.eurInrRate, decimals: 0))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                    Text(String(format: "(%.1f%%)", share * 100))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                ProgressView(value: share)
                                    .tint(cat.swiftUIColor)
                            }
                        }
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Overview")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    CurrencyToggleButton(currencyRaw: $currencyRaw)
                }
            }
        }
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon).foregroundStyle(color)
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            Text(value)
                .font(.headline.bold())
                .monospacedDigit()
                .minimumScaleFactor(0.8)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct CurrencyToggleButton: View {
    @Binding var currencyRaw: String
    var body: some View {
        Button {
            currencyRaw = currencyRaw == AppCurrency.eur.rawValue ? AppCurrency.inr.rawValue : AppCurrency.eur.rawValue
        } label: {
            Text(currencyRaw == AppCurrency.eur.rawValue ? "€ EUR" : "₹ INR")
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(.tertiarySystemFill), in: Capsule())
        }
    }
}
