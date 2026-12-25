import Foundation
import Combine
#if canImport(FoundationModels)
import FoundationModels
#endif

enum LocalAIMode: String, Sendable {
    case onDeviceDeterministic = "On-Device Quant + Heuristic Engine"
    case foundationModel = "Apple On-Device Foundation Model"
}

enum CopilotScenario: String, CaseIterable, Identifiable, Sendable {
    case baseline = "Baseline"
    case expenseShock15 = "+15% Spend Shock"
    case debtPrepayBoost = "Debt Prepay Boost"
    case cashDeployment = "Cash Deployment"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .baseline: return "Current live cashflow, wealth, debt & snapshot posture"
        case .expenseShock15: return "Simulates +15% monthly outflow & buffer compression"
        case .debtPrepayBoost: return "Simulates redirecting excess liquid cash toward debt carry"
        case .cashDeployment: return "Simulates shifting excess cash (>18 mo runway) into yield/assets"
        }
    }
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

    var lockedWealthEUR: Double {
        max(0, grossWealthEUR - liquidWealthEUR)
    }

    var debtToGrossWealthRatioPct: Double {
        grossWealthEUR > 0 ? (totalDebtEUR / grossWealthEUR) * 100.0 : 0
    }

    var liquidRunwayMonths: Double {
        monthlyOutflowEUR > 0 ? liquidWealthEUR / monthlyOutflowEUR : (liquidWealthEUR > 0 ? 99.0 : 0)
    }

    var cashflowMarginPct: Double {
        monthlyIncomeEUR > 0 ? (netCashflowEUR / monthlyIncomeEUR) * 100.0 : 0
    }

    var estimatedAnnualDebtCarryEUR: Double {
        totalDebtEUR * max(0, highestAprPct) / 100.0
    }
}

struct FinancialHealthScore: Sendable {
    let overallScore: Int
    let gradeLabel: String
    let liquidityScore: Int
    let cashflowScore: Int
    let leverageScore: Int
    let momentumScore: Int
    let executiveVerdict: String
}

struct LocalAIInsight: Identifiable, Sendable {
    let id: UUID
    let categoryTag: String
    let title: String
    let metricText: String
    let detail: String
    let actionStep: String
    let severityColorHex: String

    init(
        id: UUID = UUID(),
        categoryTag: String = "QUANT",
        title: String,
        metricText: String,
        detail: String,
        actionStep: String = "",
        severityColorHex: String
    ) {
        self.id = id
        self.categoryTag = categoryTag
        self.title = title
        self.metricText = metricText
        self.detail = detail
        self.actionStep = actionStep
        self.severityColorHex = severityColorHex
    }
}

struct ScenarioSimulationResult: Sendable {
    let scenario: CopilotScenario
    let headline: String
    let projectedMonthlyCashflowEUR: Double
    let projectedRunwayMonths: Double
    let projectedAnnualInterestSavedEUR: Double
    let commentary: String
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable(description: "Structured executive financial brief and concrete next steps")
struct GuidedFinancialBrief {
    @Guide(description: "One-sentence executive diagnosis of balance sheet resilience and primary trade-off")
    var executiveDiagnosis: String
    @Guide(description: "Primary risk or opportunity identified across cashflow, liquidity, debt, and snapshots")
    var keyTradeOff: String
    @Guide(description: "Single most concrete analytical check or action to perform next")
    var nextAction: String
}
#endif

@MainActor
final class LocalAIEngine: ObservableObject {
    @Published var mode: LocalAIMode = .onDeviceDeterministic
    @Published var narrativeSummary: String = ""
    @Published var followUpAnswer: String = ""
    @Published var isGenerating: Bool = false
    @Published var isAvailable: Bool = true
    @Published var lastErrorMessage: String?

    let aiStatusNote: String = "100% On-Device · Zero Cloud/External Transfer · Deterministic + FoundationModels Hybrid"

    #if canImport(FoundationModels)
    private var activeSessionAny: AnyObject?
    #endif

    init() {}

    func refreshAvailability() {
        lastErrorMessage = nil
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                isAvailable = true
                mode = .foundationModel
                return
            case .unavailable:
                break
            @unknown default:
                break
            }
        }
        #endif
        isAvailable = true
        mode = .onDeviceDeterministic
    }

    func computeHealthScore(from snapshot: LocalFinancialContextSnapshot) -> FinancialHealthScore {
        let runway = snapshot.liquidRunwayMonths
        let liqScore: Int = {
            if snapshot.monthlyOutflowEUR <= 0 { return snapshot.liquidWealthEUR > 0 ? 25 : 10 }
            if runway < 1.5 { return 5 }
            if runway < 3.0 { return 12 }
            if runway < 6.0 { return 21 }
            if runway <= 24.0 { return 30 }
            return 25
        }()

        let cfScore: Int = {
            if snapshot.netCashflowEUR < 0 { return 6 }
            var pts = 14
            if snapshot.netCashflowEUR >= 250 { pts += 6 } else if snapshot.netCashflowEUR >= 50 { pts += 3 }
            if snapshot.savingsRatePct >= 25 { pts += 10 } else if snapshot.savingsRatePct >= 12 { pts += 6 } else if snapshot.savingsRatePct > 0 { pts += 3 }
            return min(30, pts)
        }()

        let levScore: Int = {
            if snapshot.totalDebtEUR <= 0 { return 25 }
            let debtRatio = snapshot.debtToGrossWealthRatioPct
            var pts = 22
            if debtRatio > 60 { pts -= 10 } else if debtRatio > 35 { pts -= 5 }
            if snapshot.highestAprPct >= 7.0 { pts -= 8 } else if snapshot.highestAprPct >= 5.0 { pts -= 4 }
            return max(4, pts)
        }()

        let momScore: Int = {
            guard snapshot.snapshotCount >= 2, let delta = snapshot.latestSnapshotDeltaEUR else {
                return snapshot.snapshotCount == 1 ? 6 : 2
            }
            return delta >= 0 ? 15 : 8
        }()

        let total = max(0, min(100, liqScore + cfScore + levScore + momScore))
        let grade: String = {
            if total >= 78 { return "Resilient" }
            if total >= 55 { return "Balanced" }
            return "Needs Attention"
        }()

        let verdict: String = {
            if snapshot.netCashflowEUR < 0 {
                return "Monthly outflow exceeds inflow—protect liquidity and close the cashflow gap first."
            }
            if snapshot.totalDebtEUR > 0 && snapshot.highestAprPct >= 5.0 {
                return "Strong asset base tempered by high-APR debt carry—benchmark guaranteed payoff vs. expected return."
            }
            if snapshot.liquidRunwayMonths > 24 && snapshot.monthlyOutflowEUR > 0 {
                return "Substantial liquid runway with surplus cash—stress-test deployment vs. debt reduction and tax/liquidity rules."
            }
            return "Balanced balance sheet; monitor cashflow margin and log periodic net worth snapshots."
        }()

        return FinancialHealthScore(
            overallScore: total,
            gradeLabel: grade,
            liquidityScore: liqScore,
            cashflowScore: cfScore,
            leverageScore: levScore,
            momentumScore: momScore,
            executiveVerdict: verdict
        )
    }

    func simulateScenario(
        _ scenario: CopilotScenario,
        snapshot: LocalFinancialContextSnapshot,
        currency: AppCurrency,
        eurToInr: Double
    ) -> ScenarioSimulationResult {
        let rate = (currency == .inr && eurToInr > 0) ? eurToInr : 1.0
        switch scenario {
        case .baseline:
            let cfText = MoneyFormatter.format(snapshot.netCashflowEUR, currency: currency, eurToInr: rate, decimals: 0)
            let runStr = String(format: "%.1f", snapshot.liquidRunwayMonths)
            let savStr = String(format: "%.1f", snapshot.savingsRatePct)
            return ScenarioSimulationResult(
                scenario: .baseline,
                headline: "Baseline: \(cfText)/mo net · \(runStr) mo runway",
                projectedMonthlyCashflowEUR: snapshot.netCashflowEUR,
                projectedRunwayMonths: snapshot.liquidRunwayMonths,
                projectedAnnualInterestSavedEUR: 0,
                commentary: "Current run-rate with \(snapshot.snapshotCount) saved snapshot(s) and \(savStr)% investment allocation rate."
            )

        case .expenseShock15:
            let shockedOutflow = snapshot.monthlyOutflowEUR * 1.15
            let shockedCashflow = snapshot.monthlyIncomeEUR - shockedOutflow
            let shockedRunway = shockedOutflow > 0 ? snapshot.liquidWealthEUR / shockedOutflow : 0
            let cfText = MoneyFormatter.format(shockedCashflow, currency: currency, eurToInr: rate, decimals: 0)
            let shockRunStr = String(format: "%.1f", shockedRunway)
            return ScenarioSimulationResult(
                scenario: .expenseShock15,
                headline: "15% Spend Spike: \(cfText)/mo net · \(shockRunStr) mo runway",
                projectedMonthlyCashflowEUR: shockedCashflow,
                projectedRunwayMonths: shockedRunway,
                projectedAnnualInterestSavedEUR: 0,
                commentary: shockedCashflow < 0 ? "A 15% outflow jump flips monthly balance negative; verify flexible vs. fixed expenses." : "Cashflow remains positive even under a 15% monthly outflow increase."
            )

        case .debtPrepayBoost:
            let targetRunwayMonths = 12.0
            let reserveNeededEUR = snapshot.monthlyOutflowEUR * targetRunwayMonths
            let deployableCashEUR = max(0, min(snapshot.totalDebtEUR, snapshot.liquidWealthEUR - reserveNeededEUR))
            let aprFactor = max(0, snapshot.highestAprPct) / 100.0
            let annualInterestSaved = deployableCashEUR * aprFactor
            let newRunway = snapshot.monthlyOutflowEUR > 0 ? max(0, (snapshot.liquidWealthEUR - deployableCashEUR) / snapshot.monthlyOutflowEUR) : 0
            let savedText = MoneyFormatter.format(annualInterestSaved, currency: currency, eurToInr: rate, decimals: 0)
            let cashText = MoneyFormatter.format(deployableCashEUR, currency: currency, eurToInr: rate, decimals: 0)
            let aprStr = String(format: "%.2f", snapshot.highestAprPct)
            return ScenarioSimulationResult(
                scenario: .debtPrepayBoost,
                headline: "Deploy \(cashText) -> ~\(savedText)/yr interest saved",
                projectedMonthlyCashflowEUR: snapshot.netCashflowEUR + (annualInterestSaved / 12.0),
                projectedRunwayMonths: newRunway,
                projectedAnnualInterestSavedEUR: annualInterestSaved,
                commentary: "Keeps a \(Int(targetRunwayMonths))-month liquid reserve while estimating gross interest reduction at \(aprStr)% top APR (check prepayment penalties/terms)."
            )

        case .cashDeployment:
            let keepMonths = 18.0
            let excessCashEUR = max(0, snapshot.liquidWealthEUR - (snapshot.monthlyOutflowEUR * keepMonths))
            let newRunway = snapshot.monthlyOutflowEUR > 0 ? max(0, (snapshot.liquidWealthEUR - excessCashEUR) / snapshot.monthlyOutflowEUR) : 0
            let excessText = MoneyFormatter.format(excessCashEUR, currency: currency, eurToInr: rate, decimals: 0)
            let newRunStr = String(format: "%.1f", newRunway)
            return ScenarioSimulationResult(
                scenario: .cashDeployment,
                headline: "Excess Cash Above 18-Mo Runway: \(excessText)",
                projectedMonthlyCashflowEUR: snapshot.netCashflowEUR,
                projectedRunwayMonths: newRunway,
                projectedAnnualInterestSavedEUR: 0,
                commentary: "Reallocating cash above an 18-month buffer leaves \(newRunStr) months liquid; evaluate expected net return, taxes, and FX/lock-up trade-offs."
            )
        }
    }

    func buildDeterministicInsights(from snapshot: LocalFinancialContextSnapshot) -> [LocalAIInsight] {
        var items: [LocalAIInsight] = []

        let marginPct = snapshot.cashflowMarginPct
        let tightSurplus = snapshot.netCashflowEUR >= 0 && snapshot.netCashflowEUR < 100
        let cfHex = snapshot.netCashflowEUR < 0 ? "#EF4444" : (tightSurplus ? "#F59E0B" : "#10B981")
        let cfRoundStr = String(format: "%.0f", snapshot.netCashflowEUR)
        items.append(
            LocalAIInsight(
                categoryTag: "CASHFLOW",
                title: snapshot.netCashflowEUR < 0 ? "Negative Monthly Cashflow" : (tightSurplus ? "Razor-Thin Cashflow Margin" : "Cashflow & Savings Engine"),
                metricText: String(format: "%+.0f EUR/mo (%.1f%%)", snapshot.netCashflowEUR, marginPct),
                detail: String(format: "Inflow %.0f EUR vs. Outflow %.0f EUR · Investment allocation %.1f%%.", snapshot.monthlyIncomeEUR, snapshot.monthlyOutflowEUR, snapshot.savingsRatePct),
                actionStep: snapshot.netCashflowEUR < 0 ? "Audit recurring outflow categories to restore a positive monthly buffer." : (tightSurplus ? "A small expense or FX shift can erase a \(cfRoundStr) EUR/mo margin—check buffer." : "Cashflow cushion supports ongoing investments."),
                severityColorHex: cfHex
            )
        )

        let runway = snapshot.liquidRunwayMonths
        let liqSharePct = snapshot.grossWealthEUR > 0 ? (snapshot.liquidWealthEUR / snapshot.grossWealthEUR) * 100.0 : 0
        let liqHex = runway < 3 ? "#EF4444" : (runway < 6 ? "#F59E0B" : (runway > 24 ? "#3B82F6" : "#10B981"))
        items.append(
            LocalAIInsight(
                categoryTag: "LIQUIDITY",
                title: "Liquid Runway vs. Asset Mix",
                metricText: String(format: "%.1f mo (%.0f%% liq.)", runway, liqSharePct),
                detail: String(format: "Liquid %.0f EUR vs. Locked/Long-Term %.0f EUR against %.0f EUR/mo outflow.", snapshot.liquidWealthEUR, snapshot.lockedWealthEUR, snapshot.monthlyOutflowEUR),
                actionStep: runway > 24 ? "Test Cash Deployment scenario to see excess liquidity above an 18-month runway." : "Keep emergency runway aligned with income stability and fixed commitments.",
                severityColorHex: liqHex
            )
        )

        if snapshot.totalDebtEUR > 0 {
            let annualCarry = snapshot.estimatedAnnualDebtCarryEUR
            let highApr = snapshot.highestAprPct >= 5.0
            items.append(
                LocalAIInsight(
                    categoryTag: "DEBT TRADE-OFF",
                    title: snapshot.highestAprLoanName ?? "Active Debt Portfolio",
                    metricText: String(format: "%.2f%% APR · %.1f%% ratio", snapshot.highestAprPct, snapshot.debtToGrossWealthRatioPct),
                    detail: String(format: "Total debt %.0f EUR vs. %.0f EUR gross wealth · Est. annual carry at top APR: ~%.0f EUR/yr.", snapshot.totalDebtEUR, snapshot.grossWealthEUR, annualCarry),
                    actionStep: highApr ? "Compare guaranteed after-tax debt payoff against expected portfolio return." : "Check fixed-rate horizon and prepayment terms before accelerating payoff.",
                    severityColorHex: highApr ? "#F59E0B" : "#3B82F6"
                )
            )
        }

        if let delta = snapshot.latestSnapshotDeltaEUR {
            items.append(
                LocalAIInsight(
                    categoryTag: "MOMENTUM",
                    title: "Net Worth Snapshot Delta",
                    metricText: String(format: "%+.0f EUR", delta),
                    detail: String(format: "Latest change across %d snapshots · Current net worth %.0f EUR.", snapshot.snapshotCount, snapshot.netWorthEUR),
                    actionStep: "Log monthly or quarterly snapshots to track compounding net of market swings.",
                    severityColorHex: delta >= 0 ? "#10B981" : "#EF4444"
                )
            )
        } else {
            items.append(
                LocalAIInsight(
                    categoryTag: "DATA CADENCE",
                    title: "Snapshot History Needed",
                    metricText: String(format: "%d snapshot(s)", snapshot.snapshotCount),
                    detail: "At least 2 snapshots are needed to compute period-over-period net worth delta.",
                    actionStep: "Tap Snapshot in Net Worth History to capture your baseline.",
                    severityColorHex: "#F59E0B"
                )
            )
        }

        return items
    }

    func buildDeterministicSummary(
        from snapshot: LocalFinancialContextSnapshot,
        currency: AppCurrency,
        eurToInr: Double
    ) -> String {
        let score = computeHealthScore(from: snapshot)
        let rate = (currency == .inr && eurToInr > 0) ? eurToInr : 1.0
        let nw = MoneyFormatter.format(snapshot.netWorthEUR, currency: currency, eurToInr: rate, decimals: 0)
        let cf = MoneyFormatter.format(snapshot.netCashflowEUR, currency: currency, eurToInr: rate, decimals: 0)
        let liq = MoneyFormatter.format(snapshot.liquidWealthEUR, currency: currency, eurToInr: rate, decimals: 0)
        let debt = MoneyFormatter.format(snapshot.totalDebtEUR, currency: currency, eurToInr: rate, decimals: 0)
        let runStr = String(format: "%.1f", snapshot.liquidRunwayMonths)
        return "Health \(score.overallScore)/100 (\(score.gradeLabel)) for \(snapshot.profileName): Net worth \(nw) (Liquid \(liq), Debt \(debt)), monthly net \(cf), runway \(runStr) mo. \(score.executiveVerdict)"
    }

    func generateHybridNarrative(
        from snapshot: LocalFinancialContextSnapshot,
        currency: AppCurrency,
        eurToInr: Double
    ) async {
        isGenerating = true
        defer { isGenerating = false }
        lastErrorMessage = nil

        let fallback = buildDeterministicSummary(from: snapshot, currency: currency, eurToInr: eurToInr)
        let score = computeHealthScore(from: snapshot)

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                do {
                    let rate = (currency == .inr && eurToInr > 0) ? eurToInr : 1.0
                    let instructions = "You are an analytical personal finance copilot running strictly on-device. Be sharp, candid, and quantitative. Never invent figures or give legal/tax advice."
                    let session = LanguageModelSession(instructions: instructions)
                    activeSessionAny = session

                    let deltaLabel = snapshot.latestSnapshotDeltaEUR.map { String(format: "%+.0f", $0) } ?? "None"
                    let loanLabel = snapshot.highestAprLoanName ?? "None"
                    let currUpper = currency.rawValue.uppercased()
                    let rateStr = String(format: "%.2f", rate)
                    let incStr = String(format: "%.0f", snapshot.monthlyIncomeEUR)
                    let outStr = String(format: "%.0f", snapshot.monthlyOutflowEUR)
                    let netCfStr = String(format: "%+.0f", snapshot.netCashflowEUR)
                    let savStr = String(format: "%.1f", snapshot.savingsRatePct)
                    let grossStr = String(format: "%.0f", snapshot.grossWealthEUR)
                    let liqStr = String(format: "%.0f", snapshot.liquidWealthEUR)
                    let lockStr = String(format: "%.0f", snapshot.lockedWealthEUR)
                    let debtStr = String(format: "%.0f", snapshot.totalDebtEUR)
                    let debtRatStr = String(format: "%.1f", snapshot.debtToGrossWealthRatioPct)
                    let nwStr = String(format: "%.0f", snapshot.netWorthEUR)
                    let runStr = String(format: "%.1f", snapshot.liquidRunwayMonths)
                    let aprStr = String(format: "%.2f", snapshot.highestAprPct)
                    let lines: [String] = [
                        "Analyze this balance sheet and cashflow snapshot in \(currUpper) (EUR->INR rate: \(rateStr)).",
                        "Health Score: \(score.overallScore)/100 (\(score.gradeLabel)) [Liq:\(score.liquidityScore)/30, CF:\(score.cashflowScore)/30, Lev:\(score.leverageScore)/25, Mom:\(score.momentumScore)/15].",
                        "Profile: \(snapshot.profileName)",
                        "Monthly Income EUR: \(incStr)",
                        "Monthly Outflow EUR: \(outStr)",
                        "Net Cashflow EUR: \(netCfStr)",
                        "Savings/Investment Rate %: \(savStr)",
                        "Gross Wealth EUR: \(grossStr)",
                        "Liquid Wealth EUR: \(liqStr)",
                        "Locked/Long-Term Wealth EUR: \(lockStr)",
                        "Total Debt EUR: \(debtStr) (Debt/Gross Wealth: \(debtRatStr)%)",
                        "Net Worth EUR: \(nwStr)",
                        "Liquid Runway Months: \(runStr)",
                        "Top APR Loan: \(loanLabel) at \(aprStr)%",
                        "Snapshots: \(snapshot.snapshotCount), Latest Delta EUR: \(deltaLabel)"
                    ]
                    let prompt = lines.joined(separator: "\n")

                    let guided = try await session.respond(to: prompt, generating: GuidedFinancialBrief.self)
                    let b = guided.content
                    let combined = "\(b.executiveDiagnosis) Key trade-off: \(b.keyTradeOff) Next: \(b.nextAction)"
                    if !combined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        mode = .foundationModel
                        narrativeSummary = combined
                        return
                    }
                } catch {
                    lastErrorMessage = error.localizedDescription
                }
            }
        }
        #endif

        mode = .onDeviceDeterministic
        narrativeSummary = fallback
    }

    func askFollowUp(
        question: String,
        snapshot: LocalFinancialContextSnapshot,
        currency: AppCurrency,
        eurToInr: Double
    ) async {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isGenerating = true
        defer { isGenerating = false }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                do {
                    let session = (activeSessionAny as? LanguageModelSession) ?? LanguageModelSession(instructions: "Answer concisely using only the provided financial metrics and general analytical reasoning. Never invent numbers.")
                    activeSessionAny = session
                    let nwStr = String(format: "%.0f", snapshot.netWorthEUR)
                    let liqStr = String(format: "%.0f", snapshot.liquidWealthEUR)
                    let debtStr = String(format: "%.0f", snapshot.totalDebtEUR)
                    let cfStr = String(format: "%+.0f", snapshot.netCashflowEUR)
                    let runStr = String(format: "%.1f", snapshot.liquidRunwayMonths)
                    let aprStr = String(format: "%.2f", snapshot.highestAprPct)
                    let ctxPrompt = "Context: Net worth \(nwStr) EUR, Liquid \(liqStr) EUR, Debt \(debtStr) EUR, Net cashflow \(cfStr) EUR/mo, Runway \(runStr) mo, Top APR \(aprStr)%. Question: \(q)"
                    let response = try await session.respond(to: ctxPrompt)
                    let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        mode = .foundationModel
                        followUpAnswer = text
                        return
                    }
                } catch {
                    lastErrorMessage = error.localizedDescription
                }
            }
        }
        #endif

        let lower = q.lowercased()
        if lower.contains("debt") || lower.contains("loan") || lower.contains("apr") || lower.contains("pay") {
            let apr = snapshot.highestAprPct
            let loan = snapshot.highestAprLoanName ?? "top liability"
            let aprStr = String(format: "%.2f", apr)
            let carryStr = String(format: "%.0f", snapshot.estimatedAnnualDebtCarryEUR)
            let debtStr = String(format: "%.0f", snapshot.totalDebtEUR)
            let runStr = String(format: "%.1f", snapshot.liquidRunwayMonths)
            followUpAnswer = "On-Device Quant: \(loan) is at \(aprStr)% APR (~\(carryStr) EUR/yr est. carry across \(debtStr) EUR debt) while liquid runway is \(runStr) mo. Compare guaranteed \(aprStr)% debt cost against expected net return and liquidity needs."
        } else if lower.contains("cash") || lower.contains("runway") || lower.contains("liquid") || lower.contains("invest") {
            let liqStr = String(format: "%.0f", snapshot.liquidWealthEUR)
            let runStr = String(format: "%.1f", snapshot.liquidRunwayMonths)
            let lockStr = String(format: "%.0f", snapshot.lockedWealthEUR)
            followUpAnswer = "On-Device Quant: Liquid assets are \(liqStr) EUR (\(runStr) mo runway) vs. \(lockStr) EUR in locked/long-term assets. Test Debt Prepay Boost or Cash Deployment scenarios above to inspect trade-offs."
        } else {
            let cfStr = String(format: "%+.0f", snapshot.netCashflowEUR)
            let marginStr = String(format: "%.1f", snapshot.cashflowMarginPct)
            let runStr = String(format: "%.1f", snapshot.liquidRunwayMonths)
            followUpAnswer = "On-Device Quant: Net cashflow is \(cfStr) EUR/mo (\(marginStr)% of inflow) with \(runStr) mo runway. Switch scenarios above to stress-test cashflow and liquidity."
        }
    }
}
