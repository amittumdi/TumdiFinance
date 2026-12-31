import SwiftUI
import SwiftData

/// Five scores for one share, each with its reasons.
struct ScoreCardView: View {
    let symbol: String

    @Query private var profiles: [UserProfile]
    @Query private var pillars: [WealthPillar]
    @AppStorage("activeProfileID") private var activeProfileID = ""
    @AppStorage("secContactEmail") private var email = ""

    @State private var emailDraft = ""
    @State private var amountEUR: Double = 0
    @State private var data: Loaded?
    @State private var message: String?
    @State private var attempt = 0

    /// Everything downloaded once; the scores are worked out from it.
    private struct Loaded {
        var name = ""
        var trend: Score?
        var record: TrendRecord?
        var quality: Score?
        var valuation: Score?
        var climate: Score?
        var volatility = 0.0
        var marketVolatility = 0.0
        var worstFall = 0.0
    }

    private var liquidEUR: Double {
        let profile = LaunchDummySeedData.resolveActiveProfile(profiles: profiles, activeProfileID: activeProfileID)
        return BudgetTotals(pillars: pillars.filter { $0.profileId == profile?.id }).liquidWealthEUR
    }

    private func scores(_ data: Loaded) -> [Score] {
        let share = liquidEUR > 0 && amountEUR > 0 ? amountEUR / liquidEUR * 100 : nil
        let fit = ScoreCard.fit(volatility: data.volatility, marketVolatility: data.marketVolatility,
                                worstFall: data.worstFall, sharePct: share)
        return [data.trend, data.valuation, data.quality, data.climate, fit].compactMap { $0 }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if let message {
                    VStack(spacing: 10) {
                        Text(message).font(.footnote).multilineTextAlignment(.center)
                        Button("Try again") { attempt += 1 }.buttonStyle(PrimaryButtonStyle())
                    }
                    .card()
                } else if let data {
                    let all = scores(data)
                    verdictCard(data, all)
                    ForEach(all) { scoreRow($0) }
                    if let record = data.record { recordCard(record) }
                    amountCard
                    if email.isEmpty { emailCard }
                    Text("Prices: Yahoo Finance. Company accounts: US SEC filings. Sector data: French Data Library and FRED. The combined verdict has not been tested against the past. Not investment advice.")
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ProgressView("Gathering prices and accounts…").padding(.top, 40)
                }
            }
            .padding(16)
        }
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
        .navigationTitle("Score Card")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(symbol)|\(email)|\(attempt)") { await load() }
    }

    private func load() async {
        message = nil
        data = nil
        do {
            let stock = try await HistoryService.history(symbol: symbol)
            let market = try await HistoryService.history(symbol: SavedInstrument.sp500.symbol)
            var result = Loaded(name: stock.name)

            let trend = ScoreCard.trend(stock: ScoreCard.monthEnds(stock.bars),
                                        market: ScoreCard.monthEnds(market.bars))
            result.trend = trend.score
            result.record = trend.record
            if let recent = HistoryStats.make(bars: stock.bars, years: 3),
               let other = HistoryStats.make(bars: market.bars, years: 3),
               let five = HistoryStats.make(bars: stock.bars, years: 5) {
                result.volatility = recent.volatilityPct
                result.marketVolatility = other.volatilityPct
                result.worstFall = five.worstFall.pct
            }

            let profile = await HistoryService.profile(symbol: symbol)
            let code = profile.flatMap { ScoreCard.outlookCode(sector: $0.sector, industry: $0.industry) }
            var outlook: OutlookReport? = nil
            if code != nil { outlook = try? await AnalogEngine.load() }
            result.climate = ScoreCard.climate(outlook?.sectors.first { $0.code == code })

            if let type = profile?.type, type != "EQUITY" {
                result.quality = Score(title: "Business quality", points: nil, reasons: ["Funds have no company accounts."])
                result.valuation = Score(title: "Valuation", points: nil, reasons: ["Funds have no company accounts."])
            } else if email.isEmpty {
                result.quality = Score(title: "Business quality", points: nil, reasons: ["Add your email below to read the accounts."])
                result.valuation = Score(title: "Valuation", points: nil, reasons: ["Add your email below to read the accounts."])
            } else {
                do {
                    let accounts = try await AccountsService.accounts(symbol: symbol, email: email)
                    let market = await HistoryService.pricesAndSplits(symbol: symbol)
                    result.quality = ScoreCard.quality(accounts)
                    result.valuation = ScoreCard.valuation(accounts: accounts, closes: market.closes,
                                                           splits: market.splits, currency: stock.currency)
                } catch {
                    result.quality = Score(title: "Business quality", points: nil, reasons: [error.localizedDescription])
                    result.valuation = Score(title: "Valuation", points: nil, reasons: [error.localizedDescription])
                }
            }
            if Task.isCancelled { return }
            data = result
        } catch {
            if !Task.isCancelled { message = error.localizedDescription }
        }
    }

    // MARK: Cards

    private func verdictCard(_ data: Loaded, _ all: [Score]) -> some View {
        let result = ScoreCard.verdict(all)
        let color: Color = result.0 == .buy ? SleekBluePalette.positiveGreen
            : result.0 == .sell ? SleekBluePalette.negativeRed : SleekBluePalette.darkBlueInk
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(data.name) (\(symbol))").font(.subheadline.weight(.bold))
            Text(result.0.rawValue)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(color)
            Text("Total \(String(format: "%+ld", result.total)) from \(result.counted) of 5 scores. +2 or more leans Buy, −2 or less leans Sell.")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
        }
        .card()
    }

    private func scoreRow(_ score: Score) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(score.title).font(.subheadline.weight(.bold))
                Spacer()
                Text(score.points.map { $0 > 0 ? "For" : $0 < 0 ? "Against" : "Neutral" } ?? "No data")
                    .font(.caption.weight(.bold))
                    .foregroundStyle((score.points ?? 0) > 0 ? SleekBluePalette.positiveGreen
                                     : (score.points ?? 0) < 0 ? SleekBluePalette.negativeRed
                                     : SleekBluePalette.navyMutedInk)
            }
            ForEach(score.reasons, id: \.self) { Text($0).font(.caption) }
        }
        .card()
    }

    private func recordCard(_ record: TrendRecord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("What this trend meant before").font(.subheadline.weight(.bold))
            Text("After months with the same trend, it beat the S&P 500 over the next year \(String(format: "%.0f", record.beatPct))% of the time. Over all months: \(String(format: "%.0f", record.usualPct))%.")
                .font(.footnote)
            Text("\(record.similarMonths) overlapping months from \(record.separateYears) different years, so treat it as rough.")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
        }
        .card()
    }

    @ViewBuilder
    private var amountCard: some View {
        if liquidEUR > 0 {
            VStack(alignment: .leading, spacing: 8) {
                Text("How much would you invest?").font(.subheadline.weight(.bold))
                Text(MoneyFormatter.format(amountEUR, currency: .eur, decimals: 0)).font(.title3.weight(.semibold))
                Slider(value: $amountEUR, in: 0...max(1_000, liquidEUR * 0.3), step: 100)
                    .accessibilityLabel("Amount to invest")
            }
            .card()
        }
    }

    private var emailCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Unlock company accounts").font(.subheadline.weight(.bold))
            Text("The US SEC gives them free, but asks for a contact email with each request. It is stored on this iPhone and sent only to the SEC.")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
            TextField("Your email", text: $emailDraft)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .frame(minHeight: 36)
            Button("Save") { email = emailDraft.trimmingCharacters(in: .whitespaces) }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!emailDraft.contains("@"))
        }
        .card()
    }
}
