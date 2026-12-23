import Foundation

enum WritingMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case email = "Email"
    case chat = "Chat"
    case post = "Post"
    case general = "General"
    case code = "Code"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .email: "envelope"
        case .chat: "bubble.left.and.bubble.right"
        case .post: "megaphone"
        case .general: "text.cursor"
        case .code: "chevron.left.forwardslash.chevron.right"
        }
    }

    var enhancementInstruction: String {
        switch self {
        case .email:
            "Rewrite only the main body as clear email prose, matching how formal or casual the message already sounds. Keep any greeting and sign-off lines exactly as they are, and do not add a subject line, a recipient name, or facts of your own."
        case .chat:
            "Write concise, natural chat prose. Keep the tone conversational and do not add facts."
        case .post:
            "Write clear, engaging social-post prose. Preserve the meaning and do not add claims."
        case .general:
            "Clean up dictation with minimal edits. Preserve the speaker's wording and tone; fix only disfluencies, punctuation, capitalization, and clear grammatical errors."
        case .code:
            "The user is dictating literal source code. Return only the intended code, without Markdown fences or explanations. Preserve identifiers, strings, operators, indentation, and case. Convert explicitly spoken symbols and identifier casing commands. Never turn code into prose, add a sentence-ending period, or invent additional logic. A literal escape means the next term is a word, not an operator."
        }
    }
}

enum OutputLanguageMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case original = "Original language"
    case romanizedHindi = "Romanized Hindi"
    case english = "Translate to English"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .original: "character.book.closed"
        case .romanizedHindi: "textformat.abc"
        case .english: "translate"
        }
    }
}

struct AppModeMapping: Identifiable, Codable, Equatable, Sendable {
    var id: String { bundleIdentifier }
    let bundleIdentifier: String
    var applicationName: String
    var mode: WritingMode
}

enum DictationPhase: Equatable, Sendable {
    case idle
    case peek
    case listening
    case processing
    case done
    case copied
    case learned(heard: String, correction: String)
    case error(String)

    var isExpanded: Bool {
        switch self {
        case .peek, .listening, .processing, .done, .copied, .learned, .error: true
        case .idle: false
        }
    }
}

struct DictationRecord: Identifiable, Codable, Sendable {
    let id: UUID
    let createdAt: Date
    let rawText: String
    let enhancedText: String
    let mode: WritingMode
    let localeIdentifier: String
    let engine: String
    let latencyMilliseconds: Int
    let audioPath: String?
    /// Length of the recording. Missing on records from before 1.1.
    let audioSeconds: Double?
    /// The app the text was dictated into.
    let applicationName: String?
    /// Why the words did not reach the app, if they did not. The recording is
    /// kept so it can be transcribed again.
    let failure: String?

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        rawText: String,
        enhancedText: String,
        mode: WritingMode,
        localeIdentifier: String,
        engine: String,
        latencyMilliseconds: Int,
        audioPath: String? = nil,
        audioSeconds: Double? = nil,
        applicationName: String? = nil,
        failure: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.rawText = rawText
        self.enhancedText = enhancedText
        self.mode = mode
        self.localeIdentifier = localeIdentifier
        self.engine = engine
        self.latencyMilliseconds = latencyMilliseconds
        self.audioPath = audioPath
        self.audioSeconds = audioSeconds
        self.applicationName = applicationName
        self.failure = failure
    }
}

/// How long microphone recordings are kept. Transcripts are not affected.
enum RecordingRetention: Int, CaseIterable, Identifiable, Sendable {
    case forever = 0
    case month = 30
    case week = 7
    case day = 1

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .forever: "Keep recordings"
        case .month: "Delete after 30 days"
        case .week: "Delete after 7 days"
        case .day: "Delete after 1 day"
        }
    }
}

enum AirScribeError: LocalizedError {
    case microphonePermissionDenied
    case accessibilityPermissionDenied
    case secureInputActive
    case speechUnavailable
    case unsupportedLocale(String)
    case emptyTranscription
    case audioConfiguration(String)
    case clipboardCopyFailed
    case insertionNotVerified

    var errorDescription: String? {
        switch self {
        case .microphonePermissionDenied:
            "Microphone access is required for dictation."
        case .accessibilityPermissionDenied:
            "Accessibility access is required for the Control shortcut and text insertion."
        case .secureInputActive:
            "Dictation is disabled while a secure text field is active."
        case .speechUnavailable:
            "The on-device speech engine is unavailable."
        case let .unsupportedLocale(identifier):
            "The selected language (\(identifier)) is not installed or supported yet."
        case .emptyTranscription:
            "No speech was detected."
        case let .audioConfiguration(message):
            "The microphone could not be configured: \(message)"
        case .clipboardCopyFailed:
            "No text box found, and AirScribe could not copy the text."
        case .insertionNotVerified:
            "AirScribe could not confirm the text was inserted. Clipboard fallback is off, so your clipboard was left unchanged."
        }
    }
}
