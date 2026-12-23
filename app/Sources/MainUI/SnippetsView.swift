import SwiftUI

struct SnippetsView: View {
    @ObservedObject var model: AppModel
    @State private var editing: Snippet?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Snippets", detail: "Say a short phrase and AirScribe types the full text you saved.") {
                Button("New snippet") { editing = Snippet(trigger: "", text: "") }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            if model.snippets.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("For example").font(.system(size: 17, weight: .bold, design: .rounded))
                    example("my meeting link", "https://meet.example.com/your-room")
                    example("sign off with thanks", "Thanks so much for your help.\nSpeak soon!")
                    example("today’s heading", "Notes for {date}")
                }
                .padding(.horizontal, 32)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.snippets) { snippet in
                            HStack(alignment: .top, spacing: 20) {
                                Text("“\(snippet.trigger)”")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Brand.accentText)
                                    .frame(width: 200, alignment: .leading)
                                Text(snippet.text).font(.system(size: 14)).lineLimit(3)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Button("Edit") { editing = snippet }
                                Button("Delete", role: .destructive) { model.snippets.removeAll { $0.id == snippet.id } }
                            }
                            .padding(.vertical, 14)
                            .overlay(alignment: .bottom) { Divider() }
                        }
                    }
                    .padding(.horizontal, 32)
                }
            }
        }
        .sheet(item: $editing) { snippet in
            SnippetEditor(snippet: snippet, existing: model.snippets) { saved in
                if let index = model.snippets.firstIndex(where: { $0.id == saved.id }) {
                    model.snippets[index] = saved
                } else {
                    model.snippets.append(saved)
                }
            }
        }
    }

    private func example(_ trigger: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 20) {
            Text("“\(trigger)”").font(.system(size: 15, weight: .semibold)).foregroundStyle(Brand.accentText)
                .frame(width: 200, alignment: .leading)
            Text(text).font(.system(size: 14)).foregroundStyle(.secondary)
        }
    }
}

private struct SnippetEditor: View {
    @State var snippet: Snippet
    let existing: [Snippet]
    let save: (Snippet) -> Void
    @Environment(\.dismiss) private var dismiss

    private var problem: String? {
        let trigger = snippet.trigger.trimmingCharacters(in: .whitespacesAndNewlines)
        if existing.contains(where: { $0.id != snippet.id && $0.trigger.caseInsensitiveCompare(trigger) == .orderedSame }) {
            return "Another snippet already uses that phrase."
        }
        if !trigger.isEmpty, trigger.split(whereSeparator: \.isWhitespace).count < 2 {
            return "Use at least two words, so it does not fire in ordinary sentences."
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(existing.contains { $0.id == snippet.id } ? "Edit snippet" : "New snippet").font(Brand.title(22))
            TextField("When I say", text: $snippet.trigger, prompt: Text("my meeting link"))
                .textFieldStyle(.roundedBorder).controlSize(.large)
            VStack(alignment: .leading, spacing: 5) {
                Text("Type this").font(.system(size: 13))
                TextEditor(text: $snippet.text)
                    .font(.system(size: 14))
                    .frame(height: 130)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            }
            Text(problem ?? "Write {date} or {time} to fill in the current one.")
                .font(.system(size: 13))
                .foregroundStyle(problem == nil ? Color.secondary : .red)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    snippet.trigger = snippet.trigger.trimmingCharacters(in: .whitespacesAndNewlines)
                    save(snippet)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(problem != nil || snippet.text.isEmpty
                    || snippet.trigger.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 460)
    }
}
