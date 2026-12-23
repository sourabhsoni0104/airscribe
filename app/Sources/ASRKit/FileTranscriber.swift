import AVFAudio
import Foundation

/// Transcribes recordings that already exist: a dictation that failed, or an
/// audio or video file the user chose.
@MainActor
final class FileTranscriber: ObservableObject {
    enum State: Equatable {
        case idle
        case reading(name: String, progress: Double)
        case transcribing(name: String)
        case finished(name: String, text: String, seconds: Double)
        case failed(name: String, message: String)

        var isBusy: Bool {
            switch self {
            case .reading, .transcribing: true
            case .idle, .finished, .failed: false
            }
        }
    }

    struct Result: Sendable {
        let text: String
        let seconds: Double
        let engine: String
        var timings: [TranscribedWordTiming] = []
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var summary: String?
    @Published private(set) var isSummarizing = false

    private let engine: ASREngineRouter
    private var task: Task<Void, Never>?
    private var runID = UUID()

    init(engine: ASREngineRouter) {
        self.engine = engine
    }

    func start(_ url: URL, localeIdentifier: String, preferExtendedLanguages: Bool, context: String?) {
        cancel()
        let name = url.lastPathComponent
        let id = UUID()
        runID = id
        state = .reading(name: name, progress: 0)
        let report: @Sendable (Double) -> Void = { [weak self] value in
            Task { @MainActor in self?.report(value, name: name, id: id) }
        }
        task = Task { [weak self] in
            // Files dropped from other locations need explicit access.
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                guard let result = try await self?.transcribe(
                    url,
                    localeIdentifier: localeIdentifier,
                    preferExtendedLanguages: preferExtendedLanguages,
                    context: context,
                    usesSpokenCode: false,
                    progress: report
                ) else { return }
                guard let self, self.runID == id else { return }
                self.state = .finished(
                    name: name,
                    text: BasicTextEnhancer().enhance(result.text, mode: .general),
                    seconds: result.seconds
                )
            } catch {
                guard let self, self.runID == id, !Task.isCancelled else { return }
                self.state = .failed(name: name, message: error.localizedDescription)
            }
        }
    }

    private func report(_ value: Double, name: String, id: UUID) {
        guard runID == id, case .reading = state else { return }
        state = value >= 1 ? .transcribing(name: name) : .reading(name: name, progress: value)
    }

    func summarize() {
        guard case let .finished(_, text, _) = state, !isSummarizing else { return }
        let id = runID
        isSummarizing = true
        Task { [weak self] in
            let value = await MeetingSummarizer().summarize(text)
            guard let self, self.runID == id else { return }
            self.summary = value
            self.isSummarizing = false
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        runID = UUID()
        summary = nil
        isSummarizing = false
        state = .idle
    }

    func transcribe(
        _ url: URL,
        localeIdentifier: String,
        preferExtendedLanguages: Bool,
        context: String?,
        usesSpokenCode: Bool,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> Result {
        func run(systemOnly: Bool) async throws -> Result {
            let session = try await engine.makeFileSession(
                locale: Locale(identifier: localeIdentifier),
                context: context,
                preferExtendedLanguages: preferExtendedLanguages,
                usesSpokenCode: usesSpokenCode,
                systemOnly: systemOnly
            )
            do {
                let seconds = try await AudioFileReader.feed(
                    url, format: session.requiredAudioFormat, progress: progress, onBuffer: session.append
                )
                let text = try await session.finish().trimmingCharacters(in: .whitespacesAndNewlines)
                try Task.checkCancellation()
                guard !text.isEmpty else { throw AirScribeError.emptyTranscription }
                return Result(text: text, seconds: seconds, engine: session.engineName, timings: session.wordTimings)
            } catch {
                await session.cancel()
                throw error
            }
        }
        guard engine.hasModel(preferExtendedLanguages: preferExtendedLanguages, usesSpokenCode: usesSpokenCode) else {
            return try await run(systemOnly: true)
        }
        do {
            return try await run(systemOnly: false)
        } catch let error as AudioFileReader.ReadError {
            throw error
        } catch {
            try Task.checkCancellation()
            // Report the first problem if the fallback cannot help either.
            do { return try await run(systemOnly: true) } catch { try Task.checkCancellation() }
            throw error
        }
    }
}
