import SwiftUI

/// What was forecast, and how it turned out. The honest test of the methods.
struct ForecastLogView: View {
    @State private var book = ForecastBook()
    @State private var progress: [String: (months: Int, excessPct: Double?)] = [:]
    @State private var status: String?
    @State private var isWorking = false
    @State private var unreadable = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if unreadable {
                    Text("The saved log cannot be read. It has been left untouched.")
                        .font(.footnote)
                        .card()
                }
                summaryCard
                Button(isWorking ? "Working…" : "Record this month for all regions") {
                    Task { await recordAll() }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(isWorking || unreadable)
                if let status {
                    Text(status).font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(months, id: \.self) { monthCard($0) }
                Text("The first record of each month is kept and never changed. Results use only the months after the call. The log is stored on this iPhone; deleting the app deletes it.")
                    .font(.caption2)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
        }
        .background(SleekBluePalette.crispIceBlue.ignoresSafeArea())
        .navigationTitle("Forecast Log")
        .navigationBarTitleDisplayMode(.inline)
        .task { await reload() }
    }

    private var months: [Int] { Set(book.calls.map { $0.month }).sorted(by: >) }

    private func title(_ month: Int) -> String {
        let parts = DateComponents(year: month / 100, month: month % 100, day: 15)
        return Calendar(identifier: .gregorian).date(from: parts)?
            .formatted(.dateTime.month(.wide).year()) ?? String(month)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Score so far").font(.subheadline.weight(.bold))
            ForEach([ForecastCall.Method.similar, .model], id: \.self) { method in
                let calls = book.calls.filter { $0.method == method && $0.note == nil }
                let finished = calls.compactMap { $0.right }
                let running = calls.compactMap { call -> Bool? in
                    guard call.result == nil, let excess = progress[call.id]?.excessPct else { return nil }
                    return call.favoured ? excess > 0 : excess <= 0
                }
                ValueRow(
                    title: method.rawValue,
                    subtitle: running.isEmpty ? "\(calls.count) calls recorded"
                        : "Still running: \(running.filter { $0 }.count) of \(running.count) on track",
                    value: finished.isEmpty ? "No results yet"
                        : "\(finished.filter { $0 }.count) of \(finished.count) right")
            }
            Text("A coin toss gets about half right. Judge only after many finished calls, ideally from several years.")
                .font(.caption)
                .foregroundStyle(SleekBluePalette.navyMutedInk)
        }
        .card()
    }

    private func monthCard(_ month: Int) -> some View {
        let calls = book.calls.filter { $0.month == month }
            .sorted { ($0.region, $0.method.rawValue, $0.favoured ? 0 : 1) < ($1.region, $1.method.rawValue, $1.favoured ? 0 : 1) }
        return VStack(alignment: .leading, spacing: 6) {
            Text("Made in \(title(month))").font(.subheadline.weight(.bold))
            ForEach(calls) { call in
                Divider()
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("\(call.favoured ? "Beat" : "Lag"): \(call.name)")
                            .font(.footnote.weight(.semibold))
                        Spacer()
                        outcome(call)
                    }
                    Text("\(call.region) · \(call.method.rawValue)")
                        .font(.caption2)
                        .foregroundStyle(SleekBluePalette.navyMutedInk)
                    if let note = call.note {
                        Text(note).font(.caption2).foregroundStyle(SleekBluePalette.negativeRed)
                    }
                }
            }
        }
        .card()
    }

    private func outcome(_ call: ForecastCall) -> some View {
        let text: String
        let color: Color
        if call.note != nil {
            text = "Not counted"
            color = SleekBluePalette.navyMutedInk
        } else if let result = call.result, let right = call.right {
            text = "\(right ? "Right" : "Wrong"), \(String(format: "%+.1f", result)) points"
            color = right ? SleekBluePalette.positiveGreen : SleekBluePalette.negativeRed
        } else if let now = progress[call.id], let excess = now.excessPct {
            text = "\(String(format: "%+.1f", excess)) after \(now.months) of 12 months"
            color = SleekBluePalette.darkBlueInk
        } else {
            text = "Waiting for data"
            color = SleekBluePalette.navyMutedInk
        }
        return Text(text).font(.caption.weight(.semibold)).foregroundStyle(color).monospacedDigit()
    }

    /// Reads the log and brings open calls up to date.
    private func reload() async {
        guard var stored = ForecastLog.read() else {
            unreadable = true
            return
        }
        book = stored
        let open = Set(stored.calls.filter { $0.result == nil && $0.note == nil }.map { $0.region })
        var finished: [String: Double] = [:]
        for region in OutlookRegion.allCases where open.contains(region.rawValue) {
            guard let history = try? await RegionData.load(region) else { continue }
            for call in stored.calls where call.region == region.rawValue && call.result == nil {
                let now = ForecastLog.progress(of: call, in: history)
                progress[call.id] = now
                if now.months == ForecastLog.horizon { finished[call.id] = now.excessPct }
            }
        }
        guard !finished.isEmpty else { return }
        // Read again: a new record may have been added while the prices were loading.
        stored = ForecastLog.read() ?? stored
        for i in stored.calls.indices where stored.calls[i].result == nil {
            stored.calls[i].result = finished[stored.calls[i].id]
        }
        ForecastLog.save(stored)
        book = stored
    }

    private func recordAll() async {
        isWorking = true
        var missed: [String] = []
        for region in OutlookRegion.allCases {
            status = "Working out \(region.rawValue)…"
            do {
                let result = try await ForecastLog.outlook(for: region)
                ForecastLog.record(result.report, region: region, made: result.made)
                if !result.report.missing.isEmpty { missed.append("\(region.rawValue) (figures missing)") }
            } catch {
                missed.append(region.rawValue)
            }
        }
        status = missed.isEmpty ? "All regions are recorded for this month."
            : "Not recorded: \(missed.joined(separator: ", "))."
        isWorking = false
        await reload()
    }
}
