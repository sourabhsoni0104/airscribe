import AppKit
import SwiftUI

struct MenuContentView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var permissions: PermissionManager

    init(model: AppModel) {
        self.model = model
        permissions = model.permissions
    }

    var body: some View {
        Group {
            Section {
                Label(statusTitle, systemImage: statusSymbol)
                if case .listening = model.phase, !model.partialTranscript.isEmpty {
                    Text(model.partialTranscript)
                        .lineLimit(2)
                }
            }

            Section {
                Button("Open AirScribe") { model.showMainWindow() }
                Picker("Language", selection: $model.localeIdentifier) {
                    ForEach(SpokenLanguage.choices(including: model.localeIdentifier)) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu)
            }

            Section("Writing mode") {
                ForEach(WritingMode.allCases) { mode in
                    Button {
                        model.chooseMode(mode)
                    } label: {
                        if model.selectedMode == mode {
                            Label(mode.rawValue, systemImage: "checkmark")
                        } else {
                            Text(mode.rawValue)
                        }
                    }
                }
            }

            Section {
                Button("Start dictation") {
                    Task { await model.beginDictation() }
                }
                .disabled(model.phase == .listening || model.phase == .processing)

                if model.phase == .listening {
                    Button("Finish dictation") {
                        Task { await model.endDictation() }
                    }
                }

                if let latest = model.history.records.first, !latest.enhancedText.isEmpty {
                    Button("Type last dictation again") {
                        // Wait for the menu to close and focus to return to the app.
                        Task {
                            try? await Task.sleep(for: .milliseconds(250))
                            await model.insertLastDictation()
                        }
                    }
                    Button("Copy last dictation") { model.copyToClipboard(latest.enhancedText) }
                }
                Button("History…") { model.showMainWindow(.history) }
                Button("Transcribe a file…") { model.showMainWindow(.files) }
            }

            Section("Meetings") {
                Button(model.meetings.state == .recording ? "Open live transcript" : "Record a meeting…") {
                    model.showMeetings()
                }
                if model.meetings.state == .recording {
                    Button("Stop meeting") {
                        Task {
                            await model.meetings.stop(
                                localeIdentifier: model.localeIdentifier,
                                outputLanguageMode: model.outputLanguageMode
                            )
                        }
                    }
                }
            }

            Section("On-device model") {
                Label(model.modelManager.state.title, systemImage: modelStatusSymbol)
                if let progress = model.modelManager.state.progress {
                    ProgressView(value: progress)
                }
                switch model.modelManager.state {
                case .downloading, .checking, .verifying:
                    Button("Pause model download") { model.modelManager.pauseInstallation() }
                case .failed, .paused, .idle:
                    Button("Resume model download") { model.modelManager.retryInstallation() }
                case .installed:
                    EmptyView()
                }
            }

            if let session = model.recovery.interruptedSession {
                Section("Recovered recording") {
                    Text("Interrupted \(session.kind.rawValue) audio was preserved.")
                    Button("Show recovered audio") { model.recovery.revealRecoveredFiles() }
                    Button("Discard recovered audio", role: .destructive) {
                        model.recovery.discardRecoveredFiles()
                    }
                    if let error = model.recovery.lastError {
                        Text(error).foregroundStyle(.red)
                    }
                }
            }

            if !permissions.accessibilityGranted {
                Section("Setup required") {
                    Button("Allow Control & Text Access…") {
                        model.requestControlAndInsertionPermission()
                    }
                }
            }

            Section {
                Button("Setup & permissions…") { model.showOnboarding() }
                Button("Check for Updates…") { model.updates.checkForUpdates() }
                    .disabled(!model.updates.isReady)
                Button("Send Feedback…") {
                    FeedbackComposer.compose(
                        modelState: model.modelManager.state.title,
                        engine: model.history.records.first?.engine
                    )
                }
                SettingsLink { Text("Settings…") }
                Button("Quit AirScribe") {
                    // Let the menu finish dispatching the button action before its
                    // backing window disappears during application termination.
                    DispatchQueue.main.async {
                        NSApplication.shared.terminate(nil)
                    }
                }
                .keyboardShortcut("q")
            }
        }
        .onAppear { model.refreshPermissionsAndHotkey() }
    }

    private var statusTitle: String {
        switch model.phase {
        case .idle: "Ready. Hold or double-press \(model.dictationHotkey.title) to dictate"
        case .peek: "Choose a mode, then hold or double-press \(model.dictationHotkey.title)"
        case .listening: "Listening and recording… release \(model.dictationHotkey.title), or press again to stop"
        case .processing: "Transcribing and cleaning…"
        case .done: "Text inserted"
        case .copied: "No text box found, copied to clipboard"
        case let .learned(heard, correction): "Learned “\(heard)” → “\(correction)”"
        case let .error(message): message
        }
    }

    private var statusSymbol: String {
        switch model.phase {
        case .idle, .peek: "checkmark.circle"
        case .listening: "waveform"
        case .processing: "ellipsis.circle"
        case .done: "checkmark.circle.fill"
        case .copied: "doc.on.clipboard.fill"
        case .learned: "brain.fill"
        case .error: "exclamationmark.triangle"
        }
    }

    private var modelStatusSymbol: String {
        switch model.modelManager.state {
        case .installed: "checkmark.seal.fill"
        case .failed: "exclamationmark.triangle"
        case .paused: "pause.circle"
        case .idle, .checking, .downloading, .verifying: "arrow.down.circle"
        }
    }
}
