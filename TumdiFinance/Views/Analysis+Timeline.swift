import SwiftUI
import SwiftData
import Charts

extension AnalysisAIView {
    // MARK: - 2. Interactive Historical Event & Demand Correlation Timeline
    var timelineCorrelationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("\(selectedTicker) Event & Demand Timeline (2Y)", systemImage: "waveform.path.ecg")
                    .font(.headline)
                Spacer()
                if let last = activeCandles.last {
                    Text(String(format: "%.2f", last.close))
                        .font(.system(.subheadline, design: .monospaced).bold())
                        .foregroundStyle(SleekBluePalette.royalBlue)
                }
            }

            if activeCandles.isEmpty {
                Text(isLoading ? "Loading historical series…" : "No price history yet. Pull down to refresh.")
                    .font(.caption)
                    .foregroundStyle(SleekBluePalette.navyMutedInk)
                    .frame(maxWidth: .infinity, minHeight: 160, alignment: .center)
            } else {
                Chart {
                    ForEach(activeCandles) { candle in
                        LineMark(
                            x: .value("Date", candle.date),
                            y: .value("Close", candle.close)
                        )
                        .foregroundStyle(SleekBluePalette.royalBlue)
                        .interpolationMethod(.catmullRom)
                    }

                    ForEach(timelineEvents) { ev in
                        if let price = ev.priceAtEvent {
                            PointMark(
                                x: .value("Event Date", ev.date),
                                y: .value("Price", price)
                            )
                            .foregroundStyle(eventColor(ev.category))
                            .symbolSize(selectedEvent?.id == ev.id ? 140 : 70)
                        }
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 190)
                .padding(.top, 4)

                if !timelineEvents.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(timelineEvents) { ev in
                                let active = selectedEvent?.id == ev.id
                                Button {
                                    selectedEvent = ev
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(eventColor(ev.category))
                                            .frame(width: 7, height: 7)
                                        Text("\(ev.date.formatted(.dateTime.month(.abbreviated).year(.twoDigits))) · \(ev.title)")
                                            .font(.caption2.weight(.semibold))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(active ? eventColor(ev.category).opacity(0.22) : Color(.tertiarySystemGroupedBackground))
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if let ev = selectedEvent ?? timelineEvents.last {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(ev.date.formatted(date: .abbreviated, time: .omitted)) — \(ev.title) (\(ev.category))")
                                .font(.caption.bold())
                            Text(ev.impactNote)
                                .font(.caption)
                                .foregroundStyle(SleekBluePalette.navyMutedInk)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SleekBluePalette.softSkyTint)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding()
        .background(SleekBluePalette.pureWhite)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SleekBluePalette.borderBlue, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    func corrColor(_ r: Double) -> Color {
        if r >= 0.2 { return .green }
        if r <= -0.2 { return .red }
        return .orange
    }

    func eventColor(_ category: String) -> Color {
        switch category {
        case "Demand": return .green
        case "Rates": return .red
        default: return .orange
        }
    }
}
