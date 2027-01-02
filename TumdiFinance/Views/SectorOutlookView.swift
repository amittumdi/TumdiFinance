import SwiftUI

/// Sectors by region: what happened in the year after conditions that looked like today's.
struct SectorOutlookView: View {
    @AppStorage("outlookRegion") private var region: OutlookRegion = .usa
    @State private var report: OutlookReport?
    @State private var mood: [MoodReading] = []
    @State private var shownRegion: OutlookRegion?
    @State private var updated: Date?
    @State private var step = ""
    @State private var message: String?
    @State private var attempt = 0

    private func name(_ code: String) -> String {
        region.sectors.first { $0.code == code }?.name ?? code
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Picker("Region", selection: $region) {
                    ForEach(OutlookRegion.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                NavigationLink {
                    ForecastLogView()
                } label: {
                    HStack {
                        ValueRow(title: "Forecast log", subtitle: "What was forecast, and how it turned out", value: "")
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                    }
                    .card()
                }
                .buttonStyle(.plain)

                if let message {
                    VStack(spacing: 10) {
                        Text(message).font(.footnote).multilineTextAlignment(.center)
                        Button("Try again") { attempt += 1 }.buttonStyle(PrimaryButtonStyle())
                    }
                    .card()
                } else if let report, shownRegion == region {
                    if !report.missing.isEmpty {
                        Text("Could not download: \(report.missing.joined(separator: ", ")). The figures below ignore these, and nothing is written to the forecast log.")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(SleekBluePalette.negativeRed)
                            .card()
                    }
                    conditionsCard(report)
                    if !mood.isEmpty { moodCard }
                    recordCard(report)
                    if let model = report.model {
                        modelCard(model)
                    } else {
                        Text("Too little history here to train the learning model.")
                            .font(.caption)
                            .card()
                    }
                    ForEach(report.sectors) { sectorCard($0) }
                    if let updated, report.missing.isEmpty {
                        Text("Worked out \(updated.formatted(date: .abbreviated, time: .shortened)). Renewed once a day; pull down to renew now.")
                            .font(.caption2)
                            .foregroundStyle(SleekBluePalette.navyMutedInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Text(footnote)
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ProgressView("Reading the history…").padding(.top, 40)
                    Text(step).font(.caption).foregroundStyle(SleekBluePalette.navyMutedInk)
                }
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
        .navigationTitle("Sector Outlook")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(region.rawValue) \(attempt)") { await load() }
    }

    private var footnote: String {
        let source = region == .usa
            ? "Sector data: Kenneth R. French Data Library."
            : "Sector and market prices: Yahoo Finance, in local currencies. Policy rates and inflation: Bank for International Settlements, per country. News uncertainty: Baker, Bloom and Davis."
        return source + " Other economic and mood data: FRED and the Federal Reserve. Not investment advice."
    }

    /// Shows the stored result at once; works it out again only after a day.
    private func load() async {
        let wanted = region
        message = nil
        if let stored = DataCache.read(OutlookPage.self, key: OutlookPage.key(wanted), maxAge: DataCache.researchAge) {
            show(stored.value, for: wanted, saved: stored.saved)
            ForecastLog.record(stored.value.report, region: wanted, made: stored.saved)
            // A result stored by the forecast log has no mood gauges yet.
            if stored.value.mood.isEmpty, let history = try? await RegionData.load(wanted) {
                var page = stored.value
                page.mood = await MarketMood.load(history: history, region: wanted)
                if Task.isCancelled || page.mood.isEmpty { return }
                DataCache.write(page, key: OutlookPage.key(wanted), saved: stored.saved)
                mood = page.mood
            }
            return
        }
        shownRegion = nil
        step = ""
        do {
            let history = try await RegionData.load(wanted) { text in
                Task { @MainActor in step = text }
            }
            var page = OutlookPage(report: try await Self.calculate(history), mood: [])
            let saved = OutlookPage.stamp(page.report)
            // Kept even if you have moved on meanwhile, so the work is not repeated.
            DataCache.write(page, key: OutlookPage.key(wanted), saved: saved)
            ForecastLog.record(page.report, region: wanted, made: Date())
            if Task.isCancelled { return }
            show(page, for: wanted, saved: Date())
            page.mood = await MarketMood.load(history: history, region: wanted)
            if Task.isCancelled {
                // The gauges were interrupted, so calculate this region again next time.
                DataCache.remove(OutlookPage.key(wanted))
                return
            }
            DataCache.write(page, key: OutlookPage.key(wanted), saved: saved)
            mood = page.mood
        } catch {
            if !Task.isCancelled {
                message = step.isEmpty ? error.localizedDescription : "\(error.localizedDescription) Last step: \(step)."
            }
        }
    }

    private func show(_ page: OutlookPage, for wanted: OutlookRegion, saved: Date) {
        report = page.report
        mood = page.mood
        shownRegion = wanted
        updated = saved
    }

    private func refresh() async {
        SectorDataLoader.markStale()
        if region != .usa {
            for symbol in region.sectors.flatMap({ $0.symbols }) + region.marketSymbols {
                DataCache.expire(PriceHistory.self, key: "prices-\(symbol)")
            }
        }
        DataCache.remove(OutlookPage.key(region))
        shownRegion = nil
        attempt += 1
    }

    /// Off the main thread: the replay of past years takes a while.
    @concurrent
    private nonisolated static func calculate(_ history: MarketHistory) async throws -> OutlookReport {
        try AnalogEngine.report(for: history)
    }

    private var moodCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Market mood").font(.subheadline.weight(.bold))
            Text("How people and big investors feel now, and what the \(region.rawValue) market did in the year after similar readings.")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            ForEach(mood) { item in
                Divider()
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(item.title).font(.footnote.weight(.bold))
                        Spacer()
                        Text(item.zone.rawValue).font(.caption.weight(.bold))
                    }
                    Text("\(item.meaning) Now above \(String(format: "%.0f%%", item.percentile)) of past readings.")
                        .font(.caption)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                    Text("After similar: \(String(format: "%+.1f%%", item.afterPct)) on average, up \(String(format: "%.0f%%", item.afterUpPct)) of the time. Usual: \(String(format: "%+.1f%%", item.usualPct)), up \(String(format: "%.0f%%", item.usualUpPct)).")
                        .font(.caption)
                    Text("From \(item.months) overlapping months in \(item.years) years.")
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                }
            }
        }
        .card()
    }

    private func month(_ value: Int) -> String {
        let parts = DateComponents(year: value / 100, month: value % 100, day: 15)
        return Calendar(identifier: .gregorian).date(from: parts)?
            .formatted(.dateTime.month(.abbreviated).year()) ?? String(value)
    }

    private func conditionsCard(_ report: OutlookReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Conditions in \(month(report.asOfMonth))").font(.subheadline.weight(.bold))
            ValueRow(title: "\(region.rawValue) market, past year", value: String(format: "%+.1f%%", report.marketYearPct))
            ValueRow(title: "Market swings", value: String(format: "%.1f%%", report.swingPct))
            if report.local.isEmpty {
                ValueRow(title: "Short-term interest rate", value: String(format: "%.1f%%", report.ratePct))
                ValueRow(title: "Inflation", value: String(format: "%.1f%%", report.inflationPct))
            }
            ForEach(report.local) { country in
                ValueRow(title: "\(country.name) policy rate", subtitle: country.ratePct == nil ? nil : month(country.rateMonth),
                         value: country.ratePct.map { String(format: "%.2f%%", $0) } ?? "N/A")
                ValueRow(title: "\(country.name) inflation",
                         subtitle: country.inflationPct == nil ? nil : "Year to \(month(country.inflationMonth))",
                         value: country.inflationPct.map { String(format: "%.1f%%", $0) } ?? "N/A")
            }
            ValueRow(title: report.local.count > 1 ? "Average rate change in a year" : "Rate change in a year",
                     value: String(format: "%+.1f points", report.rateChangePoints))
            ValueRow(title: "World oil price in a year", value: String(format: "%+.0f%%", report.oilChangePct))
            Text("Most similar: \(report.similarMonths.prefix(6).map { month($0) }.joined(separator: ", "))")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
        }
        .card()
    }

    private func recordCard(_ report: OutlookReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How much to trust it").font(.subheadline.weight(.bold))
            if report.firstTestYear == 0 {
                Text("Too little history here to test the method on past years. Treat its leans as unproven.")
                    .font(.caption.weight(.semibold))
            } else {
                Text("The same method, replayed each December from \(String(report.firstTestYear)) to \(String(report.lastTestYear)), using only what was known then:")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                recordRow("Buy leans that were right", report.buyRecord)
                recordRow("Sell leans that were right", report.sellRecord)
                Text("A small edge at best. Sectors move together, and trading costs are left out.")
                    .font(.caption.weight(.semibold))
            }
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
        let named = { (codes: [String]) in codes.map { name($0) }.joined(separator: ", ") }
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
                Text(name(item.code)).font(.subheadline.weight(.bold))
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
