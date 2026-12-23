import SwiftUI

func clock(_ seconds: TimeInterval) -> String {
    let total = max(Int(seconds), 0)
    return total >= 3_600
        ? String(format: "%d:%02d:%02d", total / 3_600, total / 60 % 60, total % 60)
        : String(format: "%d:%02d", total / 60, total % 60)
}

struct MeetingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var coordinator: MeetingCoordinator
    @ObservedObject private var store: MeetingStore
    @StateObject private var player = MeetingPlayer()
    @State private var selectedID: UUID?
    @State private var query = ""

    init(model: AppModel) {
        self.model = model
        coordinator = model.meetings
        store = model.meetings.store
    }

    var body: some View {
        VStack(spacing: 0) {
            switch coordinator.state {
            case .recording: RecordingField(coordinator: coordinator, stop: stop)
            case .processing: ProcessingField()
            case .idle, .complete, .error: header
            }
            notices
            if store.records.isEmpty {
                if coordinator.state != .recording, coordinator.state != .processing { firstTime }
                Spacer(minLength: 0)
            } else {
                Divider()
                HStack(spacing: 0) {
                    list.frame(width: 250)
                    Divider()
                    detail.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
        .onChange(of: coordinator.latestRecord?.id) { _, id in if let id { selectedID = id } }
        .onDisappear { player.stop() }
    }

    private var header: some View {
        PageHeader(title: "Meetings", detail: "Records you and the sound of your Mac, then writes it up here. Nothing is uploaded.") {
            Button("Record a meeting", action: start)
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
        }
    }

    @ViewBuilder
    private var notices: some View {
        let problem: String? = if case let .error(message) = coordinator.state { message } else { nil }
        ForEach([problem, store.lastError, player.message, coordinator.lastWarning].compactMap { $0 }, id: \.self) { text in
            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Brand.warning)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 32)
                .padding(.bottom, 12)
        }
    }

    private var firstTime: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Press record when a call starts").font(Brand.title(22))
            Text("AirScribe hears your microphone and whatever your Mac is playing, so it works with any calling app. When you stop, you get a summary and a transcript you can search and play back.")
                .font(.system(size: 15))
                .frame(maxWidth: 520, alignment: .leading)
            Text("Tell the others before you record them.")
                .font(.system(size: 15, weight: .semibold))
        }
        .padding(32)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var list: some View {
        let found = store.search(query)
        return VStack(spacing: 0) {
            TextField("Search meetings", text: $query)
                .textFieldStyle(.roundedBorder)
                .controlSize(.large)
                .padding(12)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(found) { record in
                        MeetingRow(record: record, selected: record.id == selected?.id) { selectedID = record.id }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
            .overlay(alignment: .top) {
                if found.isEmpty { Text("No matches").foregroundStyle(.secondary).padding(.top, 20) }
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let record = selected {
            MeetingDetail(
                record: record,
                store: store,
                player: player,
                isWorking: coordinator.retranscribingID == record.id,
                canRetry: coordinator.retranscribingID == nil && coordinator.state != .recording && coordinator.state != .processing,
                copy: model.copyToClipboard,
                retry: { retry(record) },
                delete: { player.stop(); selectedID = nil; store.delete(record) }
            )
            .id(record.id)
        }
    }

    private var selected: MeetingRecord? {
        store.records.first { $0.id == selectedID } ?? store.search(query).first
    }

    private func start() {
        player.stop()
        Task {
            await coordinator.start(
                localeIdentifier: model.localeIdentifier,
                preferExtendedLanguages: model.preferExtendedLanguages,
                outputLanguageMode: model.outputLanguageMode
            )
        }
    }

    private func stop() {
        Task { await coordinator.stop(localeIdentifier: model.localeIdentifier, outputLanguageMode: model.outputLanguageMode) }
    }

    private func retry(_ record: MeetingRecord) {
        Task {
            await coordinator.transcribeAgain(
                record,
                localeIdentifier: model.localeIdentifier,
                preferExtendedLanguages: model.preferExtendedLanguages,
                outputLanguageMode: model.outputLanguageMode
            )
        }
    }
}

struct RecordingField: View {
    @ObservedObject var coordinator: MeetingCoordinator
    let stop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 24) {
                Text(clock(TimeInterval(coordinator.elapsedSeconds)))
                    .font(Brand.title(52).monospacedDigit())
                LiveWaveform(meter: coordinator.meter, barWidth: 5, spacing: 4).frame(height: 48)
                Button(action: stop) {
                    Text("Stop and write it up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 20)
                        .frame(height: 44)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Text(coordinator.systemAudioStatus).font(.system(size: 14, weight: .medium))
            if coordinator.liveTranscript.isEmpty {
                Text("Listening. Words appear here as people talk.").font(.system(size: 17))
            } else {
                ScrollView {
                    Text(coordinator.liveTranscript)
                        .font(.system(size: 17))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .defaultScrollAnchor(.bottom)
                .frame(maxHeight: 150)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 32)
        .padding(.top, 48)
        .padding(.bottom, 22)
        .background(Brand.violet)
    }
}

private struct ProcessingField: View {
    var body: some View {
        HStack(spacing: 14) {
            ProgressView().controlSize(.small).colorScheme(.dark)
            Text("Writing up your meeting").font(Brand.title(22))
            Spacer()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 32)
        .padding(.top, 48)
        .padding(.bottom, 24)
        .background(Brand.violet)
    }
}

private struct MeetingRow: View {
    let record: MeetingRecord
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text(record.title).font(.system(size: 14, weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                Text(record.failure == nil
                    ? "\(record.startedAt.formatted(.dateTime.day().month().hour().minute())), \(clock(record.duration))"
                    : "Not written up yet")
                    .font(.system(size: 13))
                    .foregroundStyle(record.failure == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Brand.warning))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Brand.violet.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct MeetingDetail: View {
    let record: MeetingRecord
    @ObservedObject var store: MeetingStore
    @ObservedObject var player: MeetingPlayer
    let isWorking: Bool
    let canRetry: Bool
    let copy: (String) -> Void
    let retry: () -> Void
    let delete: () -> Void
    @State private var title = ""
    @State private var confirmingDeletion = false
    @FocusState private var editingTitle: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    TextField("Title", text: $title)
                        .textFieldStyle(.plain)
                        .font(Brand.title(24))
                        .focused($editingTitle)
                        .onSubmit(saveTitle)
                        .onChange(of: editingTitle) { _, editing in if !editing { saveTitle() } }
                        .help("Click to rename")
                    Menu("More") {
                        Button("Copy transcript") { copy(record.transcript) }.disabled(record.transcript.isEmpty)
                        Button("Copy summary") { copy(record.summary) }.disabled(record.summary.isEmpty)
                        Menu("Save as") {
                            ForEach(MeetingExportFormat.allCases) { format in
                                Button(format.rawValue) { store.export(record, format: format) }
                            }
                        }
                        .disabled(record.transcript.isEmpty)
                        Button("Transcribe again", action: retry).disabled(!canRetry)
                        Divider()
                        Button("Delete…", role: .destructive) { confirmingDeletion = true }
                    }
                    .fixedSize()
                }
                playback
                if isWorking {
                    HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Transcribing again") }
                } else if let failure = record.failure {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("This meeting is recorded but not written up. \(failure)").font(.system(size: 15))
                        Button("Transcribe again", action: retry).buttonStyle(.borderedProminent).disabled(!canRetry)
                    }
                }
                if !record.summary.isEmpty {
                    section("Summary")
                    Text(markdown(record.summary)).font(.system(size: 15)).lineSpacing(4).textSelection(.enabled)
                }
                if !record.segments.isEmpty {
                    section("Transcript")
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(record.segments) { segment in line(segment) }
                    }
                }
            }
            .padding(26)
        }
        .onAppear { title = record.title; player.load(record) }
        .confirmationDialog("Delete this meeting?", isPresented: $confirmingDeletion) {
            Button("Delete meeting and recording", role: .destructive, action: delete)
        } message: { Text("The transcript and the recording will be gone for good.") }
    }

    private var playback: some View {
        HStack(spacing: 14) {
            Button(action: player.toggle) {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Brand.violet, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            .disabled(!player.hasAudio)
            Slider(
                value: Binding(get: { player.time }, set: { player.seek(to: $0) }),
                in: 0 ... max(player.duration, 1)
            )
            .accessibilityLabel("Position")
            Text("\(clock(player.time)) of \(clock(player.hasAudio ? player.duration : record.duration))")
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private func section(_ name: String) -> some View {
        Text(name).font(.system(size: 18, weight: .bold, design: .rounded)).accessibilityAddTraits(.isHeader)
    }

    private func line(_ segment: MeetingTranscriptSegment) -> some View {
        let current = player.isPlaying && player.time >= segment.startTime && player.time < segment.endTime
        return Button { player.play(from: segment.startTime) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(clock(segment.startTime))
                    .font(.system(size: 13).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .leading)
                VStack(alignment: .leading, spacing: 1) {
                    Text(segment.speaker == .you ? "You" : "Your Mac")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(segment.speaker == .you ? Brand.accentText : .primary)
                    Text(segment.text).font(.system(size: 15)).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(current ? Brand.violet.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Play from here")
    }

    private func saveTitle() {
        guard title != record.title else { return }
        store.updateTitle(for: record.id, title: title)
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { title = record.title }
    }

    private func markdown(_ source: String) -> AttributedString {
        (try? AttributedString(
            markdown: source.replacingOccurrences(of: "(?m)^[-*] ", with: "• ", options: .regularExpression), options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(source)
    }
}
