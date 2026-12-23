import SwiftUI

/// Colours and shapes taken from the app icon.
enum Brand {
    static let violet = Color(red: 0.427, green: 0.157, blue: 0.851)
    static let pink = Color(red: 0.859, green: 0.153, blue: 0.467)
    static let cursor = Color(red: 1, green: 0.373, blue: 0.337)
    static let lime = Color(red: 0.65, green: 0.95, blue: 0.45)

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }

    /// Orange that stays readable as text on white.
    static let warning = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(red: 1, green: 0.7, blue: 0.35, alpha: 1)
            : NSColor(red: 0.66, green: 0.29, blue: 0, alpha: 1)
    })

    /// Violet that stays readable as text in dark mode.
    static let accentText = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(red: 0.77, green: 0.66, blue: 1, alpha: 1)
            : NSColor(red: 0.427, green: 0.157, blue: 0.851, alpha: 1)
    })
}

/// The handwritten "a" from the icon, running into a sound wave.
struct ScribeStroke: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 5, y: 46))
        path.addCurve(to: CGPoint(x: 13, y: 57), control1: CGPoint(x: 6, y: 52), control2: CGPoint(x: 9, y: 57))
        path.addCurve(to: CGPoint(x: 32, y: 22), control1: CGPoint(x: 20, y: 57), control2: CGPoint(x: 27, y: 37))
        path.addCurve(to: CGPoint(x: 40.5, y: 9), control1: CGPoint(x: 34.5, y: 14), control2: CGPoint(x: 37, y: 9))
        path.addCurve(to: CGPoint(x: 47, y: 24), control1: CGPoint(x: 44, y: 9), control2: CGPoint(x: 45.5, y: 14))
        path.addCurve(to: CGPoint(x: 51.5, y: 52), control1: CGPoint(x: 48.5, y: 34), control2: CGPoint(x: 50, y: 46))
        path.addCurve(to: CGPoint(x: 58, y: 55), control1: CGPoint(x: 52.5, y: 55.5), control2: CGPoint(x: 55, y: 57.5))
        path.move(to: CGPoint(x: 21, y: 39))
        path.addCurve(to: CGPoint(x: 50, y: 35), control1: CGPoint(x: 31, y: 41.5), control2: CGPoint(x: 41, y: 40))
        path.addCurve(to: CGPoint(x: 74, y: 14), control1: CGPoint(x: 57, y: 32), control2: CGPoint(x: 66, y: 14))
        path.addCurve(to: CGPoint(x: 90, y: 54), control1: CGPoint(x: 82, y: 14), control2: CGPoint(x: 82, y: 54))
        path.addCurve(to: CGPoint(x: 106, y: 28), control1: CGPoint(x: 98, y: 54), control2: CGPoint(x: 98, y: 28))
        path.addCurve(to: CGPoint(x: 121, y: 36), control1: CGPoint(x: 113, y: 28), control2: CGPoint(x: 114, y: 36))
        path.addLine(to: CGPoint(x: 138, y: 36))
        let scale = min(rect.width / 160, rect.height / 66)
        return path.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.midY - 33 * scale).scaledBy(x: scale, y: scale)
        )
    }
}

/// Bars driven by real microphone levels, newest on the right.
struct LiveWaveform: View {
    @ObservedObject var meter: AudioMeter
    var barWidth: CGFloat = 3
    var spacing: CGFloat = 3

    var body: some View {
        GeometryReader { proxy in
            let count = max(1, min(AudioMeter.capacity, Int(proxy.size.width / (barWidth + spacing))))
            HStack(spacing: spacing) {
                ForEach(Array(meter.levels.suffix(count).enumerated()), id: \.offset) { _, level in
                    Capsule().frame(
                        width: barWidth,
                        height: max(barWidth, proxy.size.height * CGFloat(min(1, level * 1.15)))
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

struct PageHeader<Trailing: View>: View {
    let title: String
    let detail: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(Brand.title(30)).accessibilityAddTraits(.isHeader)
                Text(detail).font(.system(size: 14)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, 32)
        .padding(.top, 34)
        .padding(.bottom, 18)
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, detail: String) {
        self.init(title: title, detail: detail) { EmptyView() }
    }
}
