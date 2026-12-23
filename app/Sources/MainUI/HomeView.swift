import SwiftUI

struct HomeView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var history: HistoryStore
    @ObservedObject var navigation: MainNavigation
    @ObservedObject private var permissions: PermissionManager
    @ObservedObject private var modelManager: ModelManager

    init(model: AppModel, history: HistoryStore, navigation: MainNavigation) {
        self.model = model
        self.history = history
        self.navigation = navigation
        permissions = model.permissions
        modelManager = model.modelManager
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 30) {
                    notices
                    if history.records.isEmpty { firstSteps } else { progress; recent }
                }
                .padding(32)
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Hold \(model.dictationHotkey.keyName) and talk")
                    .font(Brand.title(38))
                    .accessibilityAddTraits(.isHeader)
                Text("Let go, and the words appear where your cursor is. Press Esc to cancel.")
                    .font(.system(size: 15, weight: .medium))
                    .opacity(0.92)
            }
            HStack(spacing: 18) {
                ZStack(alignment: .leading) {
                    if model.phase == .listening {
                        LiveWaveform(meter: model.meter, barWidth: 4, spacing: 4)
                    } else {
                        HStack(spacing: 12) {
                            ScribeStroke()
                                .stroke(.white, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                                .frame(width: 132, height: 55)
                            Capsule().fill(Brand.cursor).frame(width: 6, height: 28)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64, alignment: .leading)
                Button(model.phase == .listening ? "Finish" : "Try it now") {
                    Task { model.phase == .listening ? await model.endDictation() : await model.beginDictation() }
                }
                .buttonStyle(PillButtonStyle())
                .disabled(model.phase == .processing)
            }
            .foregroundStyle(.white)
            .padding(.leading, 34)
            .padding(.trailing, 22)
            .frame(height: 104)
            .background(.black, in: Capsule())
            Text(statusLine)
                .font(.system(size: 14, weight: .medium))
                .lineLimit(2, reservesSpace: false)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 32)
        .padding(.top, 52)
        .padding(.bottom, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.violet)
    }

    private var statusLine: String {
        switch model.phase {
        case .listening: model.partialTranscript.isEmpty ? "Listening…" : model.partialTranscript
        case .processing: "Writing it up…"
        case let .error(message): message
        default: "\(model.selectedMode.rawValue) mode, \(SpokenLanguage.displayName(for: model.localeIdentifier))"
        }
    }

    @ViewBuilder
    private var notices: some View {
        if !permissions.accessibilityGranted {
            Notice(
                text: "AirScribe cannot hear the \(model.dictationHotkey.keyName) key or type for you until you allow Accessibility.",
                button: "Fix this"
            ) { model.showOnboarding() }
        }
        let failed = history.records.filter { $0.failure != nil }.count
        if failed > 0 {
            Notice(
                text: failed == 1 ? "One dictation did not reach its app. It is saved." : "\(failed) dictations did not reach their apps. They are saved.",
                button: "Show"
            ) { navigation.page = .history }
        }
        if let value = modelManager.state.progress {
            VStack(alignment: .leading, spacing: 6) {
                Text("Downloading the accurate speech model. You can already dictate.").font(.system(size: 14))
                ProgressView(value: value)
            }
        }
    }

    private var progress: some View {
        let insights = DictationInsights(records: history.records)
        return VStack(alignment: .leading, spacing: 18) {
            Text(headline(insights))
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .bottom, spacing: 34) {
                VStack(alignment: .leading, spacing: 8) {
                    ActivityWave(days: insights.dailyWords).frame(height: 74)
                    HStack {
                        Text("4 weeks ago")
                        Spacer()
                        Text("Today")
                    }
                    .font(.system(size: 13)).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 7) {
                    fact("\(insights.wordsToday)", "words today")
                    if let speed = insights.wordsPerMinute { fact("\(speed)", "words a minute") }
                    if insights.streak > 1 { fact("\(insights.streak)", "days in a row") }
                }
                .frame(width: 170, alignment: .leading)
            }
        }
    }

    private func headline(_ insights: DictationInsights) -> String {
        let words = insights.totalWords == 1 ? "1 word" : "\(insights.totalWords.formatted()) words"
        guard insights.secondsSaved >= 60 else { return "You have dictated \(words)." }
        return "You have dictated \(words) and saved about \(DictationInsights.timeDescription(insights.secondsSaved)) of typing."
    }

    private func fact(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value).font(.system(size: 20, weight: .heavy, design: .rounded)).monospacedDigit()
            Text(label).font(.system(size: 14)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Latest").font(.system(size: 17, weight: .bold, design: .rounded))
                Spacer()
                Button("See all") { navigation.page = .history }.buttonStyle(.link)
            }
            ForEach(history.records.filter { $0.failure == nil }.prefix(4)) { record in
                HStack(alignment: .top, spacing: 14) {
                    Text(record.createdAt.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 13)).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 66, alignment: .leading)
                    Text(record.enhancedText)
                        .font(.system(size: 14)).lineLimit(2)
                    Spacer(minLength: 8)
                    CopyButton(text: record.enhancedText) { model.copyToClipboard($0) }
                }
                .padding(.vertical, 9)
                .overlay(alignment: .bottom) { Divider() }
            }
        }
    }

    private var firstSteps: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Three things to try").font(.system(size: 21, weight: .semibold, design: .rounded))
            tip("Say it your way", "Click into any text box, hold \(model.dictationHotkey.keyName), and speak. Pauses become punctuation, and “um” disappears.")
            tip("Keep your hands free", "Press \(model.dictationHotkey.keyName) twice quickly to keep listening. Press it once more to stop.")
            tip("Edit by voice", "Select some text, then say “AirScribe, make this shorter”.")
        }
    }

    private func tip(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 15, weight: .semibold))
            Text(detail).font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Four weeks of dictation drawn as a sound wave: one bar a day.
private struct ActivityWave: View {
    let days: [Int]

    var body: some View {
        GeometryReader { proxy in
            let highest = CGFloat(max(days.max() ?? 1, 1))
            HStack(spacing: 5) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, words in
                    Capsule()
                        .fill(index == days.count - 1 ? Brand.pink : words == 0 ? Color.primary.opacity(0.14) : Brand.violet)
                        .frame(maxWidth: 12)
                        // Square root keeps quiet days visible beside a very long one.
                        .frame(height: max(7, proxy.size.height * sqrt(CGFloat(words) / highest)))
                        .help("\(words) words")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .accessibilityElement()
        .accessibilityLabel("Words dictated each day for four weeks")
        .accessibilityValue(days.map(String.init).joined(separator: ", "))
    }
}

private struct Notice: View {
    let text: String
    let button: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Brand.warning)
            Text(text).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(button, action: action).controlSize(.large)
        }
        .padding(14)
        .background(.orange.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .foregroundStyle(.black)
            .padding(.horizontal, 24)
            .frame(height: 48)
            .background(.white.opacity(configuration.isPressed ? 0.8 : 1), in: Capsule())
            .contentShape(Capsule())
    }
}

struct CopyButton: View {
    let text: String
    let copy: (String) -> Void
    @State private var copied = false

    var body: some View {
        Button(copied ? "Copied" : "Copy") {
            copy(text)
            copied = true
            Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
        }
        .disabled(text.isEmpty)
    }
}
