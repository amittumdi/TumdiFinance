import SwiftUI

/// US sectors: what happened in the year after conditions that looked like today's.
struct SectorOutlookView: View {
    @State private var report: OutlookReport?
    @State private var message: String?
    @State private var attempt = 0

    private static let names = [
        "NoDur": "Everyday goods", "Durbl": "Durable goods", "Manuf": "Manufacturing", "Enrgy": "Energy",
        "Chems": "Chemicals", "BusEq": "Technology", "Telcm": "Telecom", "Utils": "Utilities",
        "Shops": "Retail", "Hlth": "Healthcare", "Money": "Finance", "Other": "Everything else"
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if let message {
                    VStack(spacing: 10) {
                        Text(message).font(.footnote).multilineTextAlignment(.center)
                        Button("Try again") { attempt += 1 }.buttonStyle(PrimaryButtonStyle())
                    }
                    .card()
                } else if let report {
                    conditionsCard(report)
                    recordCard(report)
                    if let model = report.model { modelCard(model) }
                    ForEach(report.sectors) { sectorCard($0) }
                    Text("US sectors only. Data: Kenneth R. French Data Library and FRED, for your personal use. Geopolitics and news are not included yet. This is not investment advice.")
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ProgressView("Reading decades of history…").padding(.top, 40)
                }
            }
            .padding(16)
        }
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
        .navigationTitle("Sector Outlook")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: attempt) {
            guard report == nil else { return }
            message = nil
            do {
                report = try await AnalogEngine.load()
            } catch {
                if !Task.isCancelled { message = error.localizedDescription }
            }
        }
    }

    private func month(_ value: Int) -> String {
        let parts = DateComponents(year: value / 100, month: value % 100, day: 15)
        return Calendar(identifier: .gregorian).date(from: parts)?
            .formatted(.dateTime.month(.abbreviated).year()) ?? String(value)
    }

    private func conditionsCard(_ report: OutlookReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Conditions in \(month(report.asOfMonth))").font(.subheadline.weight(.bold))
            ValueRow(title: "US market, past year", value: String(format: "%+.1f%%", report.marketYearPct))
            ValueRow(title: "Market swings", value: String(format: "%.1f%%", report.swingPct))
            ValueRow(title: "Short-term interest rate", value: String(format: "%.1f%%", report.ratePct))
            ValueRow(title: "Rate change in a year", value: String(format: "%+.1f points", report.rateChangePoints))
            ValueRow(title: "Inflation", value: String(format: "%.1f%%", report.inflationPct))
            ValueRow(title: "Oil price in a year", value: String(format: "%+.0f%%", report.oilChangePct))
            Text("Most similar: \(report.similarMonths.prefix(6).map { month($0) }.joined(separator: ", "))")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
        }
        .card()
    }

    private func recordCard(_ report: OutlookReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How much to trust it").font(.subheadline.weight(.bold))
            Text("The same method, replayed each December from \(String(report.firstTestYear)) to \(String(report.lastTestYear)), using only what was known then:")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            recordRow("Buy leans that were right", report.buyRecord)
            recordRow("Sell leans that were right", report.sellRecord)
            Text("A small edge at best. Other settings of this method scored lower, sectors move together, and trading costs are left out.")
                .font(.caption.weight(.semibold))
        }
        .card()
    }

    private func recordRow(_ title: String, _ record: TrackRecord) -> some View {
        ValueRow(title: title,
                 subtitle: "Usual odds: \(String(format: "%.0f%%", record.usualPct))",
                 value: record.total > 0
                    ? "\(String(format: "%.0f%%", record.rightPct)) of \(record.total)" : "None yet")
    }

    private func modelCard(_ model: ModelView) -> some View {
        let record = model.record
        let named = { (codes: [String]) in codes.map { Self.names[$0] ?? $0 }.joined(separator: ", ") }
        return VStack(alignment: .leading, spacing: 6) {
            Text("Learning model (experiment)").font(.subheadline.weight(.bold))
            Text("Favours: \(named(model.favoured))")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(SleekBluePalette.positiveGreen)
            Text("Least favours: \(named(model.avoided))")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(SleekBluePalette.negativeRed)
            Text("Replayed \(record.decisions) times since \(String(record.firstYear)). Favoured sectors beat the market \(String(format: "%.0f%%", record.favouredBeatPct)) of the time (any sector: \(String(format: "%.0f%%", record.usualBeatPct))). Least favoured lagged it \(String(format: "%.0f%%", record.avoidedLaggedPct)) (any sector: \(String(format: "%.0f%%", 100 - record.usualBeatPct))).")
                .font(.caption)
            Text("The three favoured returned \(String(format: "%+.1f", record.extraPerYearPct)) points a year against holding all sectors, before costs and taxes.")
                .font(.caption)
            Text("This edge is small and uneven. It can disagree with the leans below.")
                .font(.caption.weight(.semibold))
        }
        .card()
    }

    private func sectorCard(_ item: SectorOutlook) -> some View {
        let style: (text: String, color: Color)
        switch item.lean {
        case .buy: style = ("Buy lean", SleekBluePalette.positiveGreen)
        case .unclear: style = ("No clear signal", SleekBluePalette.navyMutedInk)
        case .sell: style = ("Sell lean", SleekBluePalette.negativeRed)
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(Self.names[item.code] ?? item.code).font(.subheadline.weight(.bold))
                Spacer()
                Text(style.text).font(.caption.weight(.bold)).foregroundStyle(style.color)
            }
            Text("Beat the market in \(item.beat) of \(item.cases) similar times. Usually \(String(format: "%.0f%%", item.usualPct)).")
                .font(.footnote)
            Text("Next year, typical \(String(format: "%+.0f%%", item.medianReturnPct)). Mostly between \(String(format: "%+.0f%%", item.lowReturnPct)) and \(String(format: "%+.0f%%", item.highReturnPct)).")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
        }
        .card()
    }
}
