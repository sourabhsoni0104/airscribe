import AppKit
import AVFAudio
import Combine
import SwiftUI

struct HistoryView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var store: HistoryStore
    @StateObject private var player = RecordingPlayer()
    @State private var query = ""
    @State private var onlyFailed = false
    @State private var confirmingDeletion = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "History", detail: "Everything you dictate is kept on this Mac, and only on this Mac.") {
                Button("Delete all…", role: .destructive) { confirmingDeletion = true }
                    .disabled(store.records.isEmpty)
            }
            HStack(spacing: 14) {
                TextField("Search words or apps", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                if store.records.contains(where: { $0.failure != nil }) || onlyFailed {
                    Toggle("Only undelivered", isOn: $onlyFailed)
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 12)
            if let message = player.message ?? store.lastError {
                Text(message).font(.system(size: 13)).foregroundStyle(.red).padding(.horizontal, 32).padding(.bottom, 8)
            }
            if groups.isEmpty {
                ContentUnavailableView(
                    store.records.isEmpty ? "Nothing here yet" : "No matches",
                    systemImage: "waveform",
                    description: Text(store.records.isEmpty ? "Your dictations will appear here." : "Try another word.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(groups, id: \.day) { group in
                            Text(dayName(group.day))
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .padding(.top, 20).padding(.bottom, 2)
                            ForEach(group.records) { record in
                                HistoryRow(
                                    record: record,
                                    isPlaying: player.playingID == record.id,
                                    isWorking: model.retranscribing.contains(record.id),
                                    play: { player.toggle(record) },
                                    copy: model.copyToClipboard,
                                    retry: { Task { await model.transcribeAgain(record) } },
                                    delete: { player.stop(); store.delete(record) }
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 32)
                    .padding(.bottom, 32)
                }
            }
        }
        .onDisappear { player.stop() }
        .confirmationDialog("Delete all dictations and recordings?", isPresented: $confirmingDeletion) {
            Button("Delete all", role: .destructive) { player.stop(); try? store.deleteAll() }
        } message: {
            Text("This cannot be undone.")
        }
    }

    private var groups: [(day: Date, records: [DictationRecord])] {
        let shown = store.search(query.trimmingCharacters(in: .whitespaces)).filter { !onlyFailed || $0.failure != nil }
        return Dictionary(grouping: shown) { Calendar.current.startOfDay(for: $0.createdAt) }
            .sorted { $0.key > $1.key }
            .map { (day: $0.key, records: $0.value) }
    }

    private func dayName(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

private struct HistoryRow: View {
    let record: DictationRecord
    let isPlaying: Bool
    let isWorking: Bool
    let play: () -> Void
    let copy: (String) -> Void
    let retry: () -> Void
    let delete: () -> Void
    @State private var showsOriginal = false

    private var hasAudio: Bool { record.audioPath.map(FileManager.default.fileExists(atPath:)) ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let failure = record.failure {
                Label("Not delivered. \(failure)", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Brand.warning)
            }
            if !record.enhancedText.isEmpty {
                Text(showsOriginal ? record.rawText : record.enhancedText)
                    .font(.system(size: 15))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 14) {
                Text(details).font(.system(size: 13)).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                if isWorking { ProgressView().controlSize(.small) }
                if hasAudio {
                    Button(isPlaying ? "Stop" : "Play", action: play)
                    if record.failure != nil {
                        Button("Transcribe again", action: retry).buttonStyle(.borderedProminent).disabled(isWorking)
                    }
                }
                CopyButton(text: record.enhancedText, copy: copy)
                Menu {
                    if hasAudio, record.failure == nil { Button("Transcribe again", action: retry).disabled(isWorking) }
                    if record.rawText != record.enhancedText {
                        Button(showsOriginal ? "Show cleaned text" : "Show what was heard") { showsOriginal.toggle() }
                    }
                    Button("Save as text…") { TextExport.save(record.enhancedText, name: "Dictation") }
                    Divider()
                    Button("Delete", role: .destructive, action: delete)
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("More")
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var details: String {
        var parts = [record.createdAt.formatted(date: .omitted, time: .shortened)]
        if let app = record.applicationName { parts.append(app) }
        parts.append(record.mode.rawValue)
        if let seconds = record.audioSeconds, seconds >= 1 { parts.append("\(Int(seconds.rounded())) s") }
        return parts.joined(separator: ", ")
    }
}

@MainActor
private final class RecordingPlayer: ObservableObject {
    @Published private(set) var playingID: UUID?
    @Published private(set) var message: String?
    private var player: AVAudioPlayer?
    private var finishTask: Task<Void, Never>?

    func toggle(_ record: DictationRecord) {
        if playingID == record.id { return stop() }
        stop()
        guard let path = record.audioPath else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: URL(filePath: path))
            guard player.play() else { throw CocoaError(.fileReadCorruptFile) }
            self.player = player
            playingID = record.id
            message = nil
            finishTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(player.duration + 0.2))
                if !Task.isCancelled { self?.stop() }
            }
        } catch {
            message = "This recording could not be played."
        }
    }

    func stop() {
        finishTask?.cancel()
        player?.stop()
        player = nil
        playingID = nil
    }
}

@MainActor
enum TextExport {
    static func save(_ text: String, name: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(name).txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
