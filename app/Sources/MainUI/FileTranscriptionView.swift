import SwiftUI
import UniformTypeIdentifiers

struct FileTranscriptionView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var transcriber: FileTranscriber
    @State private var isTargeted = false
    @State private var isChoosing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Transcribe a file", detail: "Voice notes, lectures, interviews, or the sound from a video. Nothing is uploaded.") {
                Picker("Spoken language", selection: $model.localeIdentifier) {
                    ForEach(SpokenLanguage.choices(including: model.localeIdentifier)) { Text($0.name).tag($0.id) }
                }
                .frame(width: 270)
                .disabled(transcriber.state.isBusy)
            }
            content.padding(.horizontal, 32).padding(.bottom, 32)
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            guard !transcriber.state.isBusy, let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in model.transcribeFile(url) }
            }
            return true
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.audio, .movie]) { result in
            if case let .success(url) = result { model.transcribeFile(url) }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch transcriber.state {
        case .idle:
            dropArea(title: "Drop an audio or video file here", detail: nil)
        case let .failed(name, message):
            dropArea(title: "\(name) could not be transcribed", detail: message)
        case let .reading(name, progress):
            working(name: name, label: "Reading the audio", progress: progress)
        case let .transcribing(name):
            working(name: name, label: "Transcribing. Long recordings take a while.", progress: nil)
        case let .finished(name, text, seconds):
            finished(name: name, text: text, seconds: seconds)
        }
    }

    private func dropArea(title: String, detail: String?) -> some View {
        VStack(spacing: 16) {
            ScribeStroke()
                .stroke(style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                .foregroundStyle(isTargeted ? .white : Brand.violet)
                .frame(width: 174, height: 72)
            Text(title).font(.system(size: 20, weight: .bold, design: .rounded)).multilineTextAlignment(.center)
            if let detail { Text(detail).font(.system(size: 14)).multilineTextAlignment(.center) }
            Button("Choose a file…") { isChoosing = true }.controlSize(.large)
        }
        .padding(24)
        .foregroundStyle(isTargeted ? .white : .primary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isTargeted ? Brand.violet : Brand.violet.opacity(0.1), in: RoundedRectangle(cornerRadius: 24))
    }

    private func working(name: String, label: String, progress: Double?) -> some View {
        VStack(spacing: 14) {
            Text(name).font(.system(size: 20, weight: .bold, design: .rounded)).lineLimit(1).truncationMode(.middle)
            if let progress { ProgressView(value: progress).frame(width: 300) } else { ProgressView().controlSize(.regular) }
            Text(label).font(.system(size: 14)).foregroundStyle(.secondary)
            Button("Cancel") { transcriber.cancel() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func finished(name: String, text: String, seconds: Double) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text("\(name), \(DictationInsights.timeDescription(seconds)), \(DictationInsights.wordCount(text).formatted()) words")
                    .font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Spacer()
                CopyButton(text: text, copy: model.copyToClipboard)
                Button("Save…") { TextExport.save(text, name: (name as NSString).deletingPathExtension) }
                Button("Summarize") { transcriber.summarize() }
                    .disabled(transcriber.isSummarizing || transcriber.summary != nil)
                Button("New file") { transcriber.cancel() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if transcriber.isSummarizing { ProgressView("Summarizing on this Mac").controlSize(.small) }
                    if let summary = transcriber.summary {
                        Text(LocalizedStringKey(summary))
                            .font(.system(size: 14)).textSelection(.enabled)
                            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Brand.violet.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
                    }
                    Text(text).font(.system(size: 16)).lineSpacing(5).textSelection(.enabled)
                        .frame(maxWidth: 680, alignment: .leading)
                }
            }
        }
    }
}
