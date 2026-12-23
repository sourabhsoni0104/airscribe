import AppKit
import SwiftUI

enum MainPage: String, CaseIterable, Identifiable {
    case home = "Home"
    case history = "History"
    case meetings = "Meetings"
    case files = "Transcribe a file"
    case snippets = "Snippets"
    case vocabulary = "Vocabulary"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .history: "clock"
        case .meetings: "person.2"
        case .files: "doc.badge.arrow.up"
        case .snippets: "text.insert"
        case .vocabulary: "character.book.closed"
        }
    }
}

@MainActor
final class MainNavigation: ObservableObject {
    @Published var page: MainPage = .home
}

@MainActor
final class MainWindowController: NSWindowController, NSWindowDelegate {
    static let shared = MainWindowController()
    private let navigation = MainNavigation()

    private init() { super.init(window: nil) }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(model: AppModel, page: MainPage) {
        navigation.page = page
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 980, height: 700),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "AirScribe"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 820, height: 560)
            window.setFrameAutosaveName("AirScribeMain")
            if !window.setFrameUsingName("AirScribeMain") { window.center() }
            window.contentView = NSHostingView(rootView: MainView(model: model, navigation: navigation))
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct MainView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var navigation: MainNavigation
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            Group {
                switch navigation.page {
                case .home: HomeView(model: model, history: model.history, navigation: navigation)
                case .history: HistoryView(model: model, store: model.history)
                case .meetings: MeetingsView(model: model)
                case .files: FileTranscriptionView(model: model, transcriber: model.fileTranscriber)
                case .snippets: SnippetsView(model: model)
                case .vocabulary: VocabularyView(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .textBackgroundColor))
        }
        .ignoresSafeArea()
        .tint(Brand.violet)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("AirScribe")
                .font(Brand.title(19))
                .padding(.leading, 10)
                .padding(.bottom, 14)
            ForEach(MainPage.allCases) { page in
                SidebarRow(title: page.rawValue, systemImage: page.systemImage, selected: navigation.page == page) {
                    navigation.page = page
                }
            }
            Spacer()
            SidebarRow(title: "Settings", systemImage: "gearshape", selected: false) { openSettings() }
        }
        .padding(.horizontal, 12)
        .padding(.top, 54)
        .padding(.bottom, 14)
        .frame(width: 206)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct SidebarRow: View {
    let title: String
    let systemImage: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage).frame(width: 20)
                Text(title)
                Spacer(minLength: 0)
            }
            .font(.system(size: 14, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? .white : .primary)
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(
                selected ? Brand.violet : Color.primary.opacity(hovering ? 0.07 : 0),
                in: RoundedRectangle(cornerRadius: 9)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
