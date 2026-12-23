import AppKit
import SwiftUI

@main
struct AirScribeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(model: model)
        } label: {
            Image(systemName: model.phase == .listening ? "waveform" : "waveform.badge.mic")
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(model: model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        AppModel.shared.start()
        if !AppModel.shared.onboardingComplete {
            OnboardingWindowController.shared.show(model: AppModel.shared)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        AppModel.shared.refreshPermissionsAndHotkey()
    }

    func applicationWillTerminate(_ notification: Notification) {
        Task { await AppModel.shared.cancelDictation() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if url.isFileURL { return openFile(url) }
            guard url.scheme == "airscribe" else { continue }
            switch url.host {
            case "meetings": AppModel.shared.showMeetings()
            case "history": AppModel.shared.showMainWindow(.history)
            default: AppModel.shared.showMainWindow()
            }
        }
    }

    /// Opening the app again from Finder or Spotlight did nothing visible,
    /// because AirScribe has no Dock icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { AppModel.shared.showMainWindow() }
        return true
    }

    private func openFile(_ url: URL) {
        AppModel.shared.showMainWindow(.files)
        AppModel.shared.transcribeFile(url)
    }
}
