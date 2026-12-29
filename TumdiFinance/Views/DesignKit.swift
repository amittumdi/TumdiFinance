import SwiftUI

/// Building blocks of the redesigned screens.
extension View {
    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(SleekBluePalette.pureWhite, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct BarSegment {
    let value: Double
    let color: Color
}

struct SegmentBar: View {
    let segments: [BarSegment]
    var height: CGFloat = 14

    var body: some View {
        GeometryReader { proxy in
            let visible = segments.filter { $0.value > 0 }
            let total = visible.reduce(0) { $0 + $1.value }
            let width = max(0, proxy.size.width - CGFloat(max(visible.count - 1, 0)) * 3)
            HStack(spacing: 3) {
                ForEach(visible.indices, id: \.self) { i in
                    visible[i].color.frame(width: total > 0 ? width * CGFloat(visible[i].value / total) : 0)
                }
            }
        }
        .frame(height: height)
        .background(SleekBluePalette.borderBlue.opacity(0.4))
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

struct ValueRow: View {
    var dot: Color? = nil
    let title: String
    var subtitle: String? = nil
    let value: String
    var valueColor: Color = SleekBluePalette.darkBlueInk

    var body: some View {
        HStack(spacing: 10) {
            if let dot {
                Circle().fill(dot).frame(width: 10, height: 10)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(SleekBluePalette.navyMutedInk)
                }
            }
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(valueColor)
                .monospacedDigit()
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(SleekBluePalette.royalBlue, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .foregroundStyle(SleekBluePalette.crispIceBlue)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct Sparkline: View {
    let values: [Double]
    let color: Color
    var height: CGFloat = 56

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                guard values.count > 1, let low = values.min(), let high = values.max() else { return }
                let range = max(high - low, 0.000001)
                for (i, value) in values.enumerated() {
                    let point = CGPoint(
                        x: proxy.size.width * CGFloat(i) / CGFloat(values.count - 1),
                        y: proxy.size.height * CGFloat(1 - (value - low) / range))
                    if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
