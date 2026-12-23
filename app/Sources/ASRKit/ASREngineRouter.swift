@preconcurrency import AVFAudio
import Foundation
import Qwen3ASR

enum QwenLanguageHint {
    // The pinned Swift backend interpolates this value directly into
    // `language <NAME><asr_text>`; it does not convert ISO locale codes.
    // Canonical names: QwenLM/Qwen3-ASR, qwen_asr/inference/utils.py.
    private static let names = [
        "zh": "Chinese", "en": "English", "yue": "Cantonese",
        "ar": "Arabic", "de": "German", "fr": "French", "es": "Spanish",
        "pt": "Portuguese", "id": "Indonesian", "it": "Italian", "ko": "Korean",
        "ru": "Russian", "th": "Thai", "vi": "Vietnamese", "ja": "Japanese",
        "tr": "Turkish", "hi": "Hindi", "ms": "Malay", "nl": "Dutch",
        "sv": "Swedish", "da": "Danish", "fi": "Finnish", "pl": "Polish",
        "cs": "Czech", "tl": "Filipino", "fil": "Filipino", "fa": "Persian",
        "el": "Greek", "ro": "Romanian", "hu": "Hungarian", "mk": "Macedonian"
    ]

    static func canonicalName(for language: String?) -> String? {
        guard let language else { return nil }
        let value = language.trimmingCharacters(in: .whitespacesAndNewlines)
        if let name = names.values.first(where: { $0.caseInsensitiveCompare(value) == .orderedSame }) {
            return name
        }
        // Unknown/automatic languages should be detected, not forced using an
        // invalid prefix. Whisper keeps receiving ISO codes on its own path.
        let code = Locale(identifier: value).language.languageCode?.identifier
        return code.flatMap { names[$0] }
    }
}

@MainActor
final class ASREngineRouter: TranscriptionEngine, @unchecked Sendable {
    let name = "AirScribe Models"

    private let modelManager: ModelManager
    private let languagePackManager: LanguagePackManager
    private let appleEngine = AppleDictationEngine()
    private let qwenRuntime: QwenASRRuntime
    private let fastRuntime: QwenASRRuntime

    init(modelManager: ModelManager, languagePackManager: LanguagePackManager) {
        self.modelManager = modelManager
        self.languagePackManager = languagePackManager
        qwenRuntime = QwenASRRuntime(modelDirectory: modelManager.modelDirectory, profile: modelManager.profile)
        fastRuntime = QwenASRRuntime(modelDirectory: modelManager.directory(for: .fast), profile: .fast)
    }

    func warmUpIfAvailable() async {
        guard let runtime = availableRuntime(usesSpokenCode: false) else { return }
        try? await runtime.prepare()
    }

    private func availableRuntime(usesSpokenCode: Bool) -> QwenASRRuntime? {
        guard let profile = modelManager.availableProfile(forSpokenCode: usesSpokenCode) else { return nil }
        return profile == modelManager.profile ? qwenRuntime : fastRuntime
    }

    func makeSession(
        locale: Locale,
        context: String?,
        partialResult: @escaping @Sendable (String) -> Void
    ) async throws -> any TranscriptionSession {
        try await makeSession(
            locale: locale,
            context: context,
            preferExtendedLanguages: false,
            partialResult: partialResult
        )
    }

    /// Whether files can use a downloaded model rather than system speech.
    func hasModel(preferExtendedLanguages: Bool, usesSpokenCode: Bool) -> Bool {
        (preferExtendedLanguages && languagePackManager.state == .installed)
            || availableRuntime(usesSpokenCode: usesSpokenCode) != nil
    }

    /// A session for audio that is already recorded.
    ///
    /// Live dictation runs system speech beside the model for instant partial
    /// text. A file needs only one engine, which halves the work on long audio.
    func makeFileSession(
        locale: Locale,
        context: String?,
        preferExtendedLanguages: Bool,
        usesSpokenCode: Bool,
        systemOnly: Bool
    ) async throws -> any TranscriptionSession {
        let detectsLanguage = locale.identifier.lowercased() == "auto"
        let language = detectsLanguage ? nil : locale.language.languageCode?.identifier
        if !systemOnly, preferExtendedLanguages, languagePackManager.state == .installed {
            return ExtendedLanguageTranscriptionSession(runtime: languagePackManager.runtime, language: language)
        }
        if !systemOnly, let runtime = availableRuntime(usesSpokenCode: usesSpokenCode) {
            return QwenTranscriptionSession(runtime: runtime, language: language, context: context)
        }
        return try await appleEngine.makeSession(
            locale: detectsLanguage ? .current : locale,
            context: context,
            punctuates: !usesSpokenCode,
            partialResult: { _ in }
        )
    }

    func makeSession(
        locale: Locale,
        context: String?,
        preferExtendedLanguages: Bool = false,
        usesSpokenCode: Bool = false,
        partialResult: @escaping @Sendable (String) -> Void
    ) async throws -> any TranscriptionSession {
        let automaticallyDetectLanguage = locale.identifier.lowercased() == "auto"
        let appleLocale = automaticallyDetectLanguage ? Locale.current : locale
        let modelLanguageCode = automaticallyDetectLanguage
            ? nil
            : locale.language.languageCode?.identifier

        if preferExtendedLanguages, languagePackManager.state == .installed {
            let extended = ExtendedLanguageTranscriptionSession(
                runtime: languagePackManager.runtime,
                language: modelLanguageCode
            )
            if let apple = try? await appleEngine.makeSession(
                locale: appleLocale,
                context: context,
                partialResult: partialResult
            ) {
                return HybridExtendedTranscriptionSession(apple: apple, extended: extended, usesSpokenCode: usesSpokenCode)
            }
            return extended
        }

        guard let runtime = availableRuntime(usesSpokenCode: usesSpokenCode) else {
            return try await appleEngine.makeSession(
                locale: appleLocale,
                context: context,
                partialResult: partialResult
            )
        }

        if let apple = try? await appleEngine.makeSession(
            locale: appleLocale,
            context: context,
            partialResult: partialResult
        ) {
            let qwen = QwenTranscriptionSession(
                runtime: runtime,
                requiredAudioFormat: apple.requiredAudioFormat,
                language: modelLanguageCode,
                context: context
            )
            return HybridTranscriptionSession(apple: apple, qwen: qwen, usesSpokenCode: usesSpokenCode)
        }

        return QwenTranscriptionSession(
            runtime: runtime,
            language: modelLanguageCode,
            context: context
        )
    }
}

private final class ExtendedLanguageTranscriptionSession: TranscriptionSession, @unchecked Sendable {
    let engineName = "AirScribe Models · 100+ languages"
    let requiredAudioFormat = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!

    private let runtime: ExtendedLanguageRuntime
    private let language: String?
    private let lock = NSLock()
    private let audio = BoundedAudioSampleStore()

    var capturedAudioDuration: TimeInterval? {
        lock.withLock { audio.duration }
    }

    init(runtime: ExtendedLanguageRuntime, language: String?) {
        self.runtime = runtime
        self.language = language
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let frameCount = Int(buffer.frameLength)
        let channelCount = max(Int(buffer.format.channelCount), 1)
        var mono = [Float](repeating: 0, count: frameCount)
        for channel in 0 ..< channelCount {
            for frame in 0 ..< frameCount {
                mono[frame] += channels[channel][frame] / Float(channelCount)
            }
        }
        lock.withLock {
            audio.append(mono, sampleRate: Int(buffer.format.sampleRate.rounded()))
        }
    }

    func finish() async throws -> String {
        guard let capture = try lock.withLock({ try audio.finish() }),
              capture.sampleCount > 0 else { throw AirScribeError.emptyTranscription }
        return try await transcribeBoundedAudio(capture) { [runtime, language] samples, sampleRate in
            try await runtime.transcribe(samples: samples, sampleRate: sampleRate, language: language)
        }
    }

    func cancel() async {
        lock.withLock { audio.cancel() }
    }
}

private final class HybridExtendedTranscriptionSession: TranscriptionSession, @unchecked Sendable {
    let engineName = "AirScribe Models · 100+ languages"
    let requiredAudioFormat: AVAudioFormat
    private let apple: any TranscriptionSession
    private let extended: ExtendedLanguageTranscriptionSession
    private let usesSpokenCode: Bool

    init(apple: any TranscriptionSession, extended: ExtendedLanguageTranscriptionSession, usesSpokenCode: Bool) {
        self.apple = apple
        self.extended = extended
        self.usesSpokenCode = usesSpokenCode
        requiredAudioFormat = apple.requiredAudioFormat
    }

    var wordTimings: [TranscribedWordTiming] { apple.wordTimings }
    var capturedAudioDuration: TimeInterval? { apple.capturedAudioDuration ?? extended.capturedAudioDuration }

    func append(_ buffer: AVAudioPCMBuffer) {
        apple.append(buffer)
        extended.append(buffer)
    }

    func finish() async throws -> String {
        async let fallback = apple.finish()
        do {
            let result = try await extended.finish()
            let systemResult = try? await fallback
            guard !result.isEmpty else { throw AirScribeError.emptyTranscription }
            if usesSpokenCode { return result }
            if let systemResult {
                return PauseAwarePunctuation.apply(
                    to: result,
                    using: systemResult,
                    timings: apple.wordTimings,
                    audioDuration: apple.capturedAudioDuration
                )
            }
            return result
        } catch {
            let result = try await fallback
            guard !result.isEmpty else { throw error }
            return result
        }
    }

    func cancel() async {
        async let first: Void = apple.cancel()
        async let second: Void = extended.cancel()
        _ = await (first, second)
    }
}

actor QwenASRRuntime {
    private let modelDirectory: URL
    nonisolated let profile: SpeechModelProfile
    private var model: Qwen3ASRModel?

    init(modelDirectory: URL, profile: SpeechModelProfile = .accurate) {
        self.modelDirectory = modelDirectory
        self.profile = profile
    }

    func prepare() async throws {
        guard model == nil else { return }
        let directory = modelDirectory
        let profile = profile
        try await Task.detached(priority: .utility) {
            try ModelManager.validateInstallation(in: directory, profile: profile)
        }.value
        model = try await Qwen3ASRModel.fromPretrained(
            modelId: profile.modelID,
            cacheDir: modelDirectory,
            offlineMode: true
        )
    }

    func transcribe(
        samples: [Float],
        sampleRate: Int,
        language: String?,
        context: String?
    ) async throws -> String {
        try await prepare()
        guard let model else { throw AirScribeError.speechUnavailable }
        return model.transcribe(
            audio: samples,
            sampleRate: sampleRate,
            language: QwenLanguageHint.canonicalName(for: language),
            context: context
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private final class QwenTranscriptionSession: TranscriptionSession, @unchecked Sendable {
    var engineName: String {
        runtime.profile == .accurate ? "AirScribe Models · Qwen 1.7B" : "AirScribe Models · Qwen 0.6B"
    }
    let requiredAudioFormat: AVAudioFormat

    private let runtime: QwenASRRuntime
    private let language: String?
    private let context: String?
    private let lock = NSLock()
    private let audio = BoundedAudioSampleStore()

    var capturedAudioDuration: TimeInterval? {
        lock.withLock { audio.duration }
    }

    init(
        runtime: QwenASRRuntime,
        requiredAudioFormat: AVAudioFormat? = nil,
        language: String?,
        context: String?
    ) {
        self.runtime = runtime
        self.language = language
        self.context = context
        self.requiredAudioFormat = requiredAudioFormat
            ?? AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let frameCount = Int(buffer.frameLength)
        let channelCount = max(Int(buffer.format.channelCount), 1)
        var mono = [Float](repeating: 0, count: frameCount)
        for channel in 0 ..< channelCount {
            for frame in 0 ..< frameCount {
                mono[frame] += channels[channel][frame] / Float(channelCount)
            }
        }

        lock.withLock {
            audio.append(mono, sampleRate: Int(buffer.format.sampleRate.rounded()))
        }
    }

    func finish() async throws -> String {
        guard let capture = try lock.withLock({ try audio.finish() }) else { return "" }
        guard capture.sampleCount > 0 else { throw AirScribeError.emptyTranscription }
        return try await transcribeBoundedAudio(capture) { [runtime, language, context] samples, sampleRate in
            try await runtime.transcribe(
                samples: samples,
                sampleRate: sampleRate,
                language: language,
                context: context
            )
        }
    }

    func cancel() async {
        lock.withLock { audio.cancel() }
    }
}

private final class HybridTranscriptionSession: TranscriptionSession, @unchecked Sendable {
    private let stateLock = NSLock()
    private var resolvedEngineName = "AirScribe Models · On-device"
    var engineName: String { stateLock.withLock { resolvedEngineName } }
    let requiredAudioFormat: AVAudioFormat

    private let apple: any TranscriptionSession
    private let qwen: QwenTranscriptionSession
    private let usesSpokenCode: Bool

    init(apple: any TranscriptionSession, qwen: QwenTranscriptionSession, usesSpokenCode: Bool) {
        self.apple = apple
        self.qwen = qwen
        self.usesSpokenCode = usesSpokenCode
        resolvedEngineName = qwen.engineName
        requiredAudioFormat = apple.requiredAudioFormat
    }

    var wordTimings: [TranscribedWordTiming] { apple.wordTimings }
    var capturedAudioDuration: TimeInterval? { apple.capturedAudioDuration ?? qwen.capturedAudioDuration }

    func append(_ buffer: AVAudioPCMBuffer) {
        apple.append(buffer)
        qwen.append(buffer)
    }

    func finish() async throws -> String {
        async let appleResult = apple.finish()
        do {
            let qwenResult = try await qwen.finish()
            let systemResult = try? await appleResult
            guard !qwenResult.isEmpty else { throw AirScribeError.emptyTranscription }
            if usesSpokenCode { return qwenResult }
            let assistant = AssistantEngine()
            if let systemResult,
               assistant.invocation(in: systemResult) != nil,
               assistant.invocation(in: qwenResult) == nil {
                return systemResult
            }
            if let systemResult {
                return PauseAwarePunctuation.apply(
                    to: qwenResult,
                    using: systemResult,
                    timings: apple.wordTimings,
                    audioDuration: apple.capturedAudioDuration
                )
            }
            return qwenResult
        } catch {
            let fallback = try await appleResult
            guard !fallback.isEmpty else { throw error }
            stateLock.withLock {
                resolvedEngineName = "AirScribe Models · System fallback"
            }
            return fallback
        }
    }

    func cancel() async {
        async let cancelApple: Void = apple.cancel()
        async let cancelQwen: Void = qwen.cancel()
        _ = await (cancelApple, cancelQwen)
    }
}
