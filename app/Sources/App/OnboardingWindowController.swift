import AppKit
import SwiftUI

@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    static let shared = OnboardingWindowController()

    private var window: NSWindow?

    func show(model: AppModel) {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let content = OnboardingView(model: model)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 620),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Welcome to AirScribe"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.center()
        window.delegate = self
        window.contentView = NSHostingView(rootView: content)
        self.window = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
        window = nil
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}

struct OnboardingView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var permissions: PermissionManager
    @ObservedObject private var modelManager: ModelManager

    init(model: AppModel) {
        self.model = model
        permissions = model.permissions
        modelManager = model.modelManager
    }

    @State private var practice = ""

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                Spacer()
                ZStack {
                    Capsule().fill(.black)
                    HStack(spacing: 8) {
                        ScribeStroke()
                            .stroke(.white, style: StrokeStyle(lineWidth: 6.5, lineCap: .round, lineJoin: .round))
                            .frame(width: 118, height: 49)
                        Capsule().fill(Brand.cursor).frame(width: 6, height: 24)
                    }
                }
                .frame(width: 206, height: 86)
                Text("Talk.\nIt types.").font(Brand.title(42)).lineSpacing(-4)
                Text("Your voice stays on this Mac. No account, no cloud, no tracking.")
                    .font(.system(size: 15, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(30)
            .frame(width: 270)
            .frame(maxHeight: .infinity)
            .background(Brand.violet)

            VStack(alignment: .leading, spacing: 0) {
                Text("Set up AirScribe").font(Brand.title(26)).padding(.bottom, 10)
                SetupStep(
                    title: "Let it hear you",
                    detail: "Used only while you hold the key.",
                    done: permissions.microphoneGranted,
                    button: "Allow microphone"
                ) { Task { _ = await permissions.requestMicrophone() } }
                SetupStep(
                    title: "Let it type for you",
                    detail: permissions.accessibilityGrantIsStale
                        ? "macOS has an outdated entry for AirScribe, so it needs to be reset."
                        : "macOS calls this Accessibility. It also makes the \(model.dictationHotkey.keyName) key work.",
                    done: permissions.accessibilityGranted,
                    button: permissions.accessibilityGrantIsStale ? "Reset and allow" : "Allow typing"
                ) {
                    // A stale grant cannot be repaired by asking again: macOS
                    // already lists the app as allowed. Clear the record first.
                    Task {
                        if permissions.accessibilityGrantIsStale {
                            await permissions.resetAccessibilityPermission()
                        }
                        model.requestControlAndInsertionPermission()
                    }
                }
                modelStep
                VStack(alignment: .leading, spacing: 8) {
                    Text("Try it").font(.system(size: 16, weight: .bold, design: .rounded))
                    TextField(
                        "Practice",
                        text: $practice,
                        prompt: Text("Click here, hold \(model.dictationHotkey.keyName), say something, let go"),
                        axis: .vertical
                    )
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .lineLimit(3, reservesSpace: true)
                    .padding(12)
                    .background(Brand.violet.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                }
                .padding(.top, 18)
                Spacer(minLength: 16)
                HStack {
                    Spacer()
                    Button(permissions.microphoneGranted && permissions.accessibilityGranted ? "Start using AirScribe" : "Finish later") {
                        model.finishOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.extraLarge)
                }
            }
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .textBackgroundColor))
        }
        .ignoresSafeArea()
        .tint(Brand.violet)
        .onAppear {
            model.refreshPermissionsAndHotkey()
            modelManager.startAutomaticInstallation()
        }
    }

    private var modelStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 14) {
                StepMark(done: modelManager.state == .installed)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Download the speech model").font(.system(size: 16, weight: .bold, design: .rounded))
                    Text(modelManager.state == .installed
                        ? "Ready. Dictation now works offline."
                        : "\(modelManager.state.title.trimmingCharacters(in: CharacterSet(charactersIn: "…"))). You can dictate with Apple’s engine while it finishes.")
                        .font(.system(size: 14)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let progress = modelManager.state.progress { ProgressView(value: progress) }
                }
                Spacer(minLength: 8)
                switch modelManager.state {
                case .downloading, .checking, .verifying: Button("Pause") { modelManager.pauseInstallation() }
                case .failed, .paused, .idle: Button("Resume") { modelManager.retryInstallation() }
                case .installed: EmptyView()
                }
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Divider() }
    }
}

private struct StepMark: View {
    let done: Bool

    var body: some View {
        Image(systemName: done ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 21))
            .foregroundStyle(done ? Color.green : Color.secondary)
            .accessibilityLabel(done ? "Done" : "Not done")
    }
}

private struct SetupStep: View {
    let title: String
    let detail: String
    let done: Bool
    let button: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            StepMark(done: done)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 16, weight: .bold, design: .rounded))
                Text(detail).font(.system(size: 14)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !done { Button(button, action: action).controlSize(.large) }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Divider() }
    }
}
