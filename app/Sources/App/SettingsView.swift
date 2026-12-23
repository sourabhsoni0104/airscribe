import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $model.selectedSettingsSection) { section in
                Label(section.rawValue, systemImage: section.systemImage)
                    .tag(section)
            }
            .navigationTitle("AirScribe")
            .navigationSplitViewColumnWidth(min: 168, ideal: 184, max: 210)
        } detail: {
            Group {
                switch model.selectedSettingsSection {
                case .general: GeneralSettingsView(model: model)
                case .modes: ModesSettingsView(model: model)
                case .models: ModelSettingsView(model: model)
                case .byok: CloudPolishSettingsView(model: model)
                case .context: ContextSettingsView(model: model)
                case .privacy: PrivacySettingsView(model: model)
                case .app: MaintenanceSettingsView(model: model)
                }
            }
            .navigationTitle(model.selectedSettingsSection.rawValue)
        }
        .frame(width: 820, height: 560)
    }
}

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case modes = "Writing Modes"
    case models = "Models & Languages"
    case context = "Context & Assistant"
    case byok = "Cloud Polish"
    case privacy = "Privacy"
    case app = "App & Updates"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .modes: "slider.horizontal.3"
        case .models: "cpu"
        case .context: "viewfinder"
        case .byok: "key"
        case .privacy: "hand.raised"
        case .app: "arrow.triangle.2.circlepath"
        }
    }
}

private struct ContextSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("Private context awareness") {
                Toggle("Use active app context", isOn: $model.contextAwarenessEnabled)
                Toggle("Include clipboard text", isOn: $model.clipboardContextEnabled)
                    .disabled(!model.contextAwarenessEnabled)
                Toggle("Include visible screen text (OCR)", isOn: $model.screenContextEnabled)
                    .disabled(!model.contextAwarenessEnabled)
                Text("Off by default. Context is captured only when dictation begins, skipped in secure fields, and processed on this Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Label(model.lastContextSummary, systemImage: "lock.shield")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Inline assistant") {
                Toggle("Enable “Hey AirScribe”", isOn: $model.assistantEnabled)
                Text("Start with “AirScribe” to give a command. Select text first to edit it, for example “AirScribe, make this shorter”. Everything else is typed as you said it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Excluded apps") {
                HStack {
                    Text(model.lastExternalApplicationName.isEmpty
                         ? "Use another app, then return here."
                         : "Last used: \(model.lastExternalApplicationName)")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Exclude last app") { model.excludeLastApplicationFromContext() }
                        .disabled(model.lastExternalBundleIdentifier.isEmpty)
                }
                List {
                    ForEach(model.excludedContextApps, id: \.self) { bundleIdentifier in
                        Text(bundleIdentifier).font(.callout.monospaced())
                    }
                    .onDelete(perform: model.removeContextExclusions)
                }
                .frame(height: 100)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

private struct CloudPolishSettingsView: View {
    @ObservedObject var model: AppModel
    @State private var apiKey = ""
    @State private var statusMessage = ""

    var body: some View {
        Form {
            Section("Optional cloud polish") {
                Toggle("Send transcript text for BYOK polish", isOn: $model.cloudPolishEnabled)
                    .disabled(
                        !model.cloudKeyConfigured
                            || model.cloudModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || model.cloudEndpointNeedsAcknowledgement
                    )
                Text("Off by default. When enabled, only transcript text is sent to the endpoint below; microphone audio is never sent. AirScribe works fully without this.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Provider") {
                TextField("HTTPS responses endpoint", text: $model.cloudEndpoint)
                    .textContentType(.URL)
                if model.cloudEndpointNeedsAcknowledgement {
                    // A mistyped host would receive the user's API key, so an
                    // unrecognised destination has to be confirmed by hand.
                    VStack(alignment: .leading, spacing: 6) {
                        Label(
                            "\(model.cloudEndpointHost) is not a recognised provider. Your API key would be sent there as a bearer token.",
                            systemImage: "exclamationmark.shield.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(.orange)
                        Button("Confirm \(model.cloudEndpointHost)") {
                            model.acknowledgeCloudEndpointHost()
                        }
                    }
                }
                TextField("API model ID", text: $model.cloudModel)
                SecureField(model.cloudKeyConfigured ? "Replace saved API key" : "API key", text: $apiKey)
                HStack {
                    Button(model.cloudKeyConfigured ? "Replace key" : "Save key") { saveKey() }
                        .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if model.cloudKeyConfigured {
                        Label("Stored in Keychain", systemImage: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                        Button("Delete key", role: .destructive) { deleteKey() }
                    }
                    Spacer()
                }
                if !statusMessage.isEmpty {
                    Text(statusMessage).font(.caption).foregroundStyle(.secondary)
                }
                if let error = model.lastCloudError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section("Privacy boundary") {
                Label("On-device transcription remains the default", systemImage: "desktopcomputer")
                Label("Cloud use is visibly marked in the notch", systemImage: "eye")
                Label("Requests are not stored by AirScribe", systemImage: "externaldrive.badge.xmark")
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private func saveKey() {
        do {
            try model.saveCloudAPIKey(apiKey)
            apiKey = ""
            statusMessage = "API key saved securely."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func deleteKey() {
        do {
            try model.deleteCloudAPIKey()
            apiKey = ""
            statusMessage = "API key deleted."
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}

private struct ModesSettingsView: View {
    @ObservedObject var model: AppModel
    @State private var editingMode: WritingMode = .email
    @State private var mappingMode: WritingMode = .general

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Writing modes").font(.title2.bold())
                Spacer()
                Toggle("Choose by app", isOn: $model.automaticModeSelection)
                    .toggleStyle(.switch)
            }

            Picker("Mode", selection: $editingMode) {
                ForEach(WritingMode.allCases) { mode in
                    Label(mode.rawValue, systemImage: mode.systemImage).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Text("Tell AirScribe exactly how \(editingMode.rawValue.lowercased()) text should sound.")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: instructionBinding)
                .font(.body)
                .padding(7)
                .frame(height: 92)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 9))
            HStack {
                Button("Reset instruction") { model.resetInstruction(for: editingMode) }
                Spacer()
                Text("Applied only after transcription")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("App mappings").font(.headline)
                    Text(lastAppDescription).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("", selection: $mappingMode) {
                    ForEach(WritingMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                Button("Map last app") { model.mapLastApplication(to: mappingMode) }
                    .disabled(model.lastExternalBundleIdentifier.isEmpty)
            }

            List {
                ForEach(model.appModeMappings) { mapping in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mapping.applicationName)
                            Text(mapping.bundleIdentifier).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Picker("Mode", selection: Binding(
                            get: { mapping.mode },
                            set: { model.updateMapping(mapping.bundleIdentifier, mode: $0) }
                        )) {
                            ForEach(WritingMode.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 110)
                    }
                }
                .onDelete(perform: model.removeMappings)
            }
            .frame(minHeight: 90)
            .overlay {
                if model.appModeMappings.isEmpty {
                    ContentUnavailableView("No app mappings", systemImage: "app.badge", description: Text("Use an app, open AirScribe settings, then map the last app."))
                }
            }
        }
        .padding(24)
    }

    private var instructionBinding: Binding<String> {
        Binding(
            get: { model.modeInstructions[editingMode.rawValue] ?? editingMode.enhancementInstruction },
            set: { model.modeInstructions[editingMode.rawValue] = $0 }
        )
    }

    private var lastAppDescription: String {
        guard !model.lastExternalApplicationName.isEmpty else { return "Switch to an app once, then return here." }
        return "Last used: \(model.lastExternalApplicationName)"
    }
}

private struct ModelSettingsView: View {
    @ObservedObject var model: AppModel

    private var manager: ModelManager { model.modelManager }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("On-device speech model").font(.title2.bold())
            Text("AirScribe automatically downloads its private on-device speech models during onboarding. System transcription stays available while the download completes.")
                .foregroundStyle(.secondary)

            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("AirScribe Models").font(.headline)
                            Text("Private · on-device").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(manager.state.title).font(.callout).foregroundStyle(.secondary)
                    }
                    if let progress = manager.state.progress {
                        ProgressView(value: progress)
                    }
                    HStack {
                        switch manager.state {
                        case .downloading, .checking, .verifying:
                            Button("Pause") { manager.pauseInstallation() }
                        case .failed, .paused, .idle:
                            Button("Resume download") { manager.retryInstallation() }
                        case .installed:
                            Label("Installed and verified", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                        }
                        Spacer()
                        Button("Show model folder") { manager.revealModelDirectory() }
                    }
                }
                .padding(6)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("100+ language pack").font(.headline)
                            Text("Automatic language detection and code-switched speech")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(model.languagePackManager.state.title)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    if let progress = model.languagePackManager.state.progress {
                        ProgressView(value: progress)
                    }
                    HStack {
                        switch model.languagePackManager.state {
                        case .notInstalled:
                            Button("Install language pack") { model.languagePackManager.install() }
                        case .installing:
                            Button("Pause") { model.languagePackManager.pause() }
                        case .paused, .failed:
                            Button("Resume") { model.languagePackManager.retry() }
                        case .installed:
                            Toggle("Use for dictation and meetings", isOn: $model.preferExtendedLanguages)
                            Button("Remove", role: .destructive) {
                                model.preferExtendedLanguages = false
                                model.languagePackManager.remove()
                            }
                        }
                        Spacer()
                        Button("Show folder") { model.languagePackManager.reveal() }
                    }
                }
                .padding(6)
            }

            Label("Models run locally. Your audio is never uploaded for transcription.", systemImage: "lock.shield")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(24)
    }
}

private struct GeneralSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("Dictation") {
                Picker("Default mode", selection: $model.selectedMode) {
                    ForEach(WritingMode.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("I speak", selection: $model.localeIdentifier) {
                    ForEach(SpokenLanguage.choices(including: model.localeIdentifier)) { Text($0.name).tag($0.id) }
                }
                if model.localeIdentifier == SpokenLanguage.automatic.id {
                    Text("Best for switching between languages in one sentence, such as Hindi and English.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Picker("Output", selection: $model.outputLanguageMode) {
                    ForEach(OutputLanguageMode.allCases) { mode in
                        Label(mode.rawValue, systemImage: mode.systemImage).tag(mode)
                    }
                }
                if model.outputLanguageMode == .romanizedHindi {
                    Text("Keeps Hindi wording and meaning, but writes it in the Latin alphabet. English words remain unchanged. Choose “Detect automatically” for mixed Hindi and English speech.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Picker("Dictation hotkey", selection: $model.dictationHotkey) {
                    ForEach(DictationHotkey.allCases) { hotkey in
                        Text(hotkey.title).tag(hotkey)
                    }
                }
                Toggle("Play a sound when listening starts and stops", isOn: $model.soundsEnabled)
                Text("Hold the key to talk, or press it twice to keep listening. Press Esc to cancel.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Cleanup") {
                Toggle("Use on-device intelligence for deeper polish", isOn: $model.useAppleIntelligence)
                Toggle("Wait for polish before inserting", isOn: $model.waitForPolish)
                Text("Deterministic filler removal and punctuation are always enabled. Deeper polish is optional and remains on device.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(model.waitForPolish
                     ? "AirScribe waits, then inserts the final version once."
                     : "AirScribe inserts immediately, then safely replaces untouched text when polish finishes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Email mode") {
                Toggle("Add a greeting and sign-off", isOn: $model.emailFramingEnabled)
                Text(model.emailFramingEnabled
                     ? "A casual message gets “Hi,” and “Regards,”. A formal one gets “Dear Sir/Madam,” and “Thanking you, Yours sincerely,”. Whatever you dictate yourself is left as it is, and no recipient name is ever invented."
                     : "Only the body you dictate is written. Add your own greeting and sign-off.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Recordings") {
                Picker("Microphone recordings", selection: $model.recordingRetention) {
                    ForEach(RecordingRetention.allCases) { Text($0.title).tag($0) }
                }
                Text("Recordings let you replay a dictation or transcribe it again. Deleting them keeps the text.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("When insertion is not possible") {
                Toggle("Copy to the clipboard instead", isOn: $model.clipboardFallbackEnabled)
                Text(model.clipboardFallbackEnabled
                     ? "If no editable field can be confirmed, the transcript is placed on the clipboard. This replaces whatever you had copied."
                     : "If no editable field can be confirmed, AirScribe reports an error and leaves your clipboard untouched.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

private struct MaintenanceSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("Startup") {
                Toggle(
                    "Launch AirScribe at login",
                    isOn: Binding(
                        get: { model.launchAtLogin.isEnabled },
                        set: { model.launchAtLogin.setEnabled($0) }
                    )
                )
                if !model.launchAtLogin.statusMessage.isEmpty {
                    Text(model.launchAtLogin.statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Updates") {
                LabeledContent("Automatic checks") {
                    Label(model.updates.isReady ? "On" : "Starting", systemImage: model.updates.isReady ? "checkmark.circle.fill" : "clock")
                        .foregroundStyle(model.updates.isReady ? .green : .secondary)
                }
                Text(model.updates.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Check for Updates…") { model.updates.checkForUpdates() }
                    .disabled(!model.updates.isReady)
            }

            if let session = model.recovery.interruptedSession {
                Section("Recovered recording") {
                    Label(
                        "An interrupted \(session.kind.rawValue) recording from \(session.startedAt.formatted(date: .abbreviated, time: .shortened)) was preserved.",
                        systemImage: "lifepreserver"
                    )
                    HStack {
                        Button("Show recovered audio") { model.recovery.revealRecoveredFiles() }
                        Button("Discard", role: .destructive) { model.recovery.discardRecoveredFiles() }
                    }
                    if let error = model.recovery.lastError {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear { model.launchAtLogin.refresh() }
    }
}

private struct PrivacySettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var permissions: PermissionManager
    @State private var confirmingDeletion = false

    init(model: AppModel) {
        self.model = model
        permissions = model.permissions
    }

    var body: some View {
        Form {
            Section("On-device by default") {
                Label("No account", systemImage: "person.crop.circle.badge.xmark")
                Label("No telemetry", systemImage: "antenna.radiowaves.left.and.right.slash")
                Label("AirScribe Models and cleanup run locally", systemImage: "desktopcomputer")
            }
            Section("Permissions") {
                PermissionRow(title: "Microphone", granted: permissions.microphoneGranted) {
                    Task { _ = await permissions.requestMicrophone() }
                }
                PermissionRow(title: "Control shortcut & text insertion", granted: permissions.accessibilityGranted) {
                    model.requestControlAndInsertionPermission()
                }
                if let advice = permissions.accessibilityAdvice {
                    Label(advice, systemImage: permissions.accessibilityGrantIsStale
                          ? "exclamationmark.triangle.fill"
                          : "info.circle")
                        .font(.caption)
                        .foregroundStyle(permissions.accessibilityGrantIsStale ? .orange : .secondary)
                }
                HStack {
                    Button("Open Privacy & Security Settings") { permissions.openPrivacySettings() }
                    if permissions.accessibilityGrantIsStale {
                        Button("Reset Permission") {
                            Task {
                                if await permissions.resetAccessibilityPermission() {
                                    model.requestControlAndInsertionPermission()
                                }
                            }
                        }
                        .help("Removes the stale entry so macOS asks again")
                    }
                }
            }
            Section("Local data") {
                Text("Deletes dictation history, meeting transcripts and audio, custom vocabulary, API keys, and all downloaded model files.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let error = model.dataDeletionError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Button("Delete Everything on This Mac…", role: .destructive) {
                    confirmingDeletion = true
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear { model.refreshPermissionsAndHotkey() }
        .confirmationDialog(
            "Permanently delete all AirScribe data on this Mac?",
            isPresented: $confirmingDeletion,
            titleVisibility: .visible
        ) {
            Button("Delete Everything", role: .destructive) {
                Task { await model.deleteAllLocalData() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone. AirScribe will download its speech models again when needed.")
        }
    }
}

private struct PermissionRow: View {
    let title: String
    let granted: Bool
    let request: () -> Void

    var body: some View {
        LabeledContent(title) {
            if granted {
                Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("Allow…", action: request)
            }
        }
    }
}
