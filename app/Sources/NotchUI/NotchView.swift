import AppKit
import SwiftUI

struct NotchView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
            ZStack {
                NotchShape(radius: model.phase == .idle ? 11 : 18)
                    .fill(.black)
                    .frame(
                        height: model.phase == .idle
                            ? NotchLayout.physicalNotchHeight(on: NotchLayout.notchedScreen())
                            : nil
                    )
                    .frame(maxHeight: .infinity, alignment: .top)
                    .shadow(color: .black.opacity(model.phase == .idle ? 0 : 0.42), radius: 16, y: 9)

                content
                    .padding(.horizontal, 15)
                    .padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
            .onHover(perform: handleHover)
            .animation(.easeOut(duration: 0.10), value: model.phase)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle:
            Color.clear
        case .peek:
            VStack(spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(WritingMode.allCases) { mode in
                        Button { model.chooseMode(mode) } label: {
                            Text(mode.rawValue)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .frame(height: 32)
                                .background(model.selectedMode == mode ? Color.white : .clear, in: Capsule())
                                .foregroundStyle(model.selectedMode == mode ? .black : .white.opacity(0.82))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(model.selectedMode == mode ? "Selected" : "Not selected")
                    }
                }
                .padding(3)
                .background(.white.opacity(0.14), in: Capsule())
                HStack {
                    Text("Hold \(model.dictationHotkey.keyName) to talk")
                    Spacer()
                    Button("Open AirScribe") { model.hidePeek(); model.showMainWindow() }
                        .buttonStyle(.plain)
                        .underline()
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))
                .padding(.horizontal, 8)
            }
            .padding(.top, NotchLayout.expandedContentTopInset(on: NotchLayout.notchedScreen()))
        case .listening:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Circle().fill(Brand.cursor).frame(width: 9, height: 9)
                    LiveWaveform(meter: model.meter, barWidth: 3, spacing: 2.5)
                        .foregroundStyle(.white)
                        .frame(height: 28)
                    if let began = model.dictationBegan {
                        Text(timerInterval: began ... began.addingTimeInterval(86_400), countsDown: false)
                            .monospacedDigit()
                            .frame(width: 42, alignment: .trailing)
                    }
                }
                if model.partialTranscript.isEmpty {
                    HStack {
                        Text("\(model.selectedMode.rawValue) mode")
                        Spacer()
                        Text("Esc to cancel")
                    }
                    .foregroundStyle(.white.opacity(0.72))
                } else {
                    // Keep the newest words visible once the text outgrows two lines.
                    Text(model.partialTranscript)
                        .lineLimit(2)
                        .truncationMode(.head)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            // The top of this panel is underneath the MacBook's physical cutout.
            // Keep the live waveform below it so none of the bars are obscured.
            .padding(.top, NotchLayout.physicalNotchHeight(on: NotchLayout.notchedScreen()) + 7)
        case .processing:
            HStack(spacing: 11) {
                ProgressView().controlSize(.small).tint(.white)
                Text(model.isUsingCloud ? "Cloud polishing…" : "Writing it up…")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                if model.isUsingCloud {
                    Image(systemName: "cloud.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.orange)
                }
            }
            .padding(.top, NotchLayout.expandedContentTopInset(on: NotchLayout.notchedScreen()))
        case .done:
            Label("Inserted", systemImage: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Brand.lime)
                .padding(.top, NotchLayout.expandedContentTopInset(on: NotchLayout.notchedScreen()))
        case .copied:
            VStack(spacing: 3) {
                Label("Copied", systemImage: "doc.on.clipboard.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Brand.lime)
                Text("No text box found, paste with ⌘V")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
            }
            .padding(.top, NotchLayout.expandedContentTopInset(on: NotchLayout.notchedScreen()))
        case let .learned(heard, correction):
            VStack(spacing: 3) {
                Label("Learned", systemImage: "brain.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Brand.lime)
                Text("“\(heard)” → “\(correction)”")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(1)
            }
            .padding(.top, NotchLayout.expandedContentTopInset(on: NotchLayout.notchedScreen()))
        case let .error(message):
            HStack(spacing: 9) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(3)
            }
            .padding(.top, NotchLayout.expandedContentTopInset(on: NotchLayout.notchedScreen()))
        }
    }

    private func handleHover(_ isHovering: Bool) {
        if isHovering {
            model.showPeek()
        } else {
            model.schedulePeekDismissal()
        }
    }
}

enum NotchLayout {
    /// The UI belongs to the MacBook's physical notch, irrespective of which display
    /// contains the pointer or is currently the main display.
    static func notchedScreen() -> NSScreen? {
        NSScreen.screens.first {
            $0.auxiliaryTopLeftArea != nil && $0.auxiliaryTopRightArea != nil
        } ?? NSScreen.main ?? NSScreen.screens.first
    }

    /// Use the measured cutout rather than the screen midpoint. They normally match,
    /// but the measured value remains correct with asymmetric menu-bar safe areas.
    static func notchCenterX(on screen: NSScreen) -> CGFloat {
        guard let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea else {
            return screen.frame.midX
        }
        return (left.maxX + right.minX) / 2
    }

    static func size(
        for phase: DictationPhase,
        hasTranscript: Bool = false,
        on screen: NSScreen?
    ) -> NSSize {
        switch phase {
        case .idle:
            // A generous transparent hover strip sits below the hardware cutout so
            // the panel opens as soon as the pointer tip reaches the notch.
            // The visible black shape remains the exact physical notch size.
            return NSSize(width: physicalNotchWidth(on: screen), height: physicalNotchHeight(on: screen) + 16)
        case .peek:
            return NSSize(width: 440, height: physicalNotchHeight(on: screen) + 86)
        case .listening:
            let notchHeight = physicalNotchHeight(on: screen)
            return NSSize(width: 420, height: notchHeight + (hasTranscript ? 88 : 72))
        case .processing:
            return NSSize(width: 250, height: physicalNotchHeight(on: screen) + 44)
        case .done:
            return NSSize(width: 150, height: physicalNotchHeight(on: screen) + 36)
        case .copied:
            return NSSize(width: 310, height: physicalNotchHeight(on: screen) + 54)
        case let .learned(heard, correction):
            let contentLength = min(44, heard.count + correction.count)
            return NSSize(
                width: max(260, CGFloat(contentLength * 8)),
                height: physicalNotchHeight(on: screen) + 50
            )
        case .error:
            return NSSize(width: 420, height: physicalNotchHeight(on: screen) + 62)
        }
    }

    private static func physicalNotchWidth(on screen: NSScreen?) -> CGFloat {
        guard let screen,
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea else { return 170 }
        let measured = screen.frame.width - left.width - right.width
        return min(max(measured, 150), 230)
    }

    static func physicalNotchHeight(on screen: NSScreen?) -> CGFloat {
        guard let screen,
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea else { return 32 }
        let measured = max(left.height, right.height)
        return min(max(measured, 28), 40)
    }

    static func expandedContentTopInset(on screen: NSScreen?) -> CGFloat {
        physicalNotchHeight(on: screen) + 7
    }
}

private struct NotchShape: Shape {
    var radius: CGFloat

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - radius, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - radius),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.closeSubpath()
        return path
    }
}
