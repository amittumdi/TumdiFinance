import Foundation
import Combine

enum LocalAIMode: String, Sendable {
    case onDeviceDeterministic = "On-Device Deterministic Engine"
    case foundationModel = "Apple On-Device Model"
}

struct LocalFinancialContextSnapshot: Sendable {
    let profileName: String
    let monthlyIncomeEUR: Double
    let monthlyOutflowEUR: Double
    let netCashflowEUR: Double
    let savingsRatePct: Double
    let grossWealthEUR: Double
    let liquidWealthEUR: Double
    let totalDebtEUR: Double
    let netWorthEUR: Double
    let highestAprLoanName: String?
    let highestAprPct: Double
    let snapshotCount: Int
    let latestSnapshotDeltaEUR: Double?
}

struct LocalAIInsight: Identifiable, Sendable {
    let id: UUID
    let title: String
    let metricText: String
    let detail: String
    let severityColorHex: String

    init(
        id: UUID = UUID(),
        title: String,
        metricText: String,
        detail: String,
        severityColorHex: String
    ) {
        self.id = id
        self.title = title
        self.metricText = metricText
        self.detail = detail
        self.severityColorHex = severityColorHex
    }
}

@MainActor
final class LocalAIEngine: ObservableObject {
    @Published var mode: LocalAIMode = .onDeviceDeterministic
    @Published var narrativeSummary: String = ""
    @Published var isAvailable: Bool = true
    @Published var lastErrorMessage: String?

    let aiStatusNote: String = "Processed strictly on-device. Zero external network or cloud transfer."

    init() {}

    func refreshAvailability() {
        isAvailable = true
        lastErrorMessage = nil
        mode = .onDeviceDeterministic
    }

    func buildDeterministicInsights(from snapshot: LocalFinancialContextSnapshot) -> [LocalAIInsight] {
        var insights: [LocalAIInsight] = []

        let cashflowPositive = snapshot.netCashflowEUR >= 0
        insights.append(
            LocalAIInsight(
                title: cashflowPositive ? "Monthly Cashflow Surplus" : "Monthly Cashflow Deficit",
                metricText: String(format: "%+.0f EUR", snapshot.netCashflowEUR),
                detail: String(
                    format: "Income %.0f EUR vs. Outflow %.0f EUR (Savings rate %.1f%%).",
                    snapshot.monthlyIncomeEUR,
                    snapshot.monthlyOutflowEUR,
                    snapshot.savingsRatePct
                ),
                severityColorHex: cashflowPositive ? "#10B981" : "#EF4444"
            )
        )

        let monthsCovered = snapshot.monthlyOutflowEUR > 0
            ? snapshot.liquidWealthEUR / snapshot.monthlyOutflowEUR
            : 0
        insights.append(
            LocalAIInsight(
                title: "Liquid Runway Coverage",
                metricText: String(format: "%.1f mo", monthsCovered),
                detail: String(
                    format: "Liquid wealth %.0f EUR across %d net worth snapshot(s).",
                    snapshot.liquidWealthEUR,
                    snapshot.snapshotCount
                ),
                severityColorHex: monthsCovered >= 6 ? "#10B981" : "#F59E0B"
            )
        )

        if let loanName = snapshot.highestAprLoanName, snapshot.highestAprPct > 0 {
            insights.append(
                LocalAIInsight(
                    title: "Highest-APR Liability",
                    metricText: String(format: "%.2f%%", snapshot.highestAprPct),
                    detail: "\(loanName) carries the highest annual interest rate among active loans.",
                    severityColorHex: snapshot.highestAprPct >= 6 ? "#F59E0B" : "#3B82F6"
                )
            )
        }

        if let delta = snapshot.latestSnapshotDeltaEUR {
            insights.append(
                LocalAIInsight(
                    title: "Latest Snapshot Change",
                    metricText: String(format: "%+.0f EUR", delta),
                    detail: "Change in recorded net worth between your last two snapshots.",
                    severityColorHex: delta >= 0 ? "#10B981" : "#EF4444"
                )
            )
        }

        return insights
    }

    func buildDeterministicSummary(
        from snapshot: LocalFinancialContextSnapshot,
        currency: AppCurrency,
        eurToInr: Double
    ) -> String {
        let rate = (currency == .inr && eurToInr > 0) ? eurToInr : 1.0
        let incomeText = MoneyFormatter.format(snapshot.monthlyIncomeEUR, currency: currency, eurToInr: rate, decimals: 0)
        let outflowText = MoneyFormatter.format(snapshot.monthlyOutflowEUR, currency: currency, eurToInr: rate, decimals: 0)
        let netWorthText = MoneyFormatter.format(snapshot.netWorthEUR, currency: currency, eurToInr: rate, decimals: 0)
        let cashflowText = MoneyFormatter.format(snapshot.netCashflowEUR, currency: currency, eurToInr: rate, decimals: 0)

        return """
        \(snapshot.profileName): Net worth is \(netWorthText), with monthly inflow of \(incomeText), \
        outflow of \(outflowText), and net balance of \(cashflowText) (\(String(format: "%.1f%%", snapshot.savingsRatePct)) savings rate).
        """
    }

    func generateHybridNarrative(
        from snapshot: LocalFinancialContextSnapshot,
        currency: AppCurrency,
        eurToInr: Double
    ) async {
        lastErrorMessage = nil
        narrativeSummary = buildDeterministicSummary(from: snapshot, currency: currency, eurToInr: eurToInr)
    }
}
