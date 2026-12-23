import AVFAudio
import XCTest
@testable import AirScribe

final class SnippetExpanderTests: XCTestCase {
    private let expander = SnippetExpander([
        Snippet(trigger: "my address", text: "221B Baker Street"),
        Snippet(trigger: "my address in full", text: "221B Baker Street\nLondon"),
        Snippet(trigger: "price note", text: "Costs $1 \\ day, see my address"),
        Snippet(trigger: "मेरा पता", text: "जयपुर"),
        Snippet(trigger: "  ", text: "never")
    ])

    func testWholeDictationIsInsertedExactlyAsSaved() {
        XCTAssertEqual(expander.exactMatch("My address."), "221B Baker Street")
        XCTAssertEqual(expander.exactMatch("my address in full"), "221B Baker Street\nLondon")
        XCTAssertNil(expander.exactMatch("send my address"))
        XCTAssertNil(expander.exactMatch(""))
    }

    func testPhrasesExpandInsideSentencesAndLongestWins() {
        XCTAssertEqual(expander.expand("Send it to my address, please."), "Send it to 221B Baker Street, please.")
        XCTAssertEqual(expander.expand("Use my address in full."), "Use 221B Baker Street\nLondon.")
        XCTAssertEqual(expander.expand("Update my addresses."), "Update my addresses.")
        XCTAssertEqual(expander.expand("यह मेरा पता है"), "यह जयपुर है")
    }

    func testSavedTextIsLiteralAndNotExpandedAgain() {
        XCTAssertEqual(expander.expand("Add the price note"), "Add the Costs $1 \\ day, see my address")
    }

    func testDatePlaceholder() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let dated = SnippetExpander([Snippet(trigger: "notes heading", text: "Notes, {date}")])
        XCTAssertEqual(
            dated.exactMatch("notes heading", now: now),
            "Notes, " + now.formatted(date: .long, time: .omitted)
        )
    }
}

final class SelectionEditorTests: XCTestCase {
    func testExactEditsNeedNoModel() {
        XCTAssertEqual(SelectionEditor.apply("make this uppercase", to: "hello"), "HELLO")
        XCTAssertEqual(SelectionEditor.apply("Turn it into all caps", to: "hello"), "HELLO")
        XCTAssertEqual(SelectionEditor.apply("make this a bullet list", to: "Buy milk. Call Asha."), "- Buy milk.\n- Call Asha.")
        XCTAssertEqual(SelectionEditor.apply("numbered list", to: "- one\n- two\n"), "1. one\n2. two")
        XCTAssertEqual(SelectionEditor.apply("sort these lines", to: "pear\napple"), "apple\npear")
    }

    func testOtherCommandsAreLeftForTheModel() {
        XCTAssertNil(SelectionEditor.apply("make this shorter", to: "hello"))
        XCTAssertNil(SelectionEditor.apply("translate the list to Hindi", to: "hello"))
    }

    func testAvailableIntelligenceEditsTheSelection() async throws {
        let engine = AssistantEngine()
        guard FoundationTextEnhancer().isAvailable else { throw XCTSkip("Apple Intelligence is unavailable.") }
        let source = "I just wanted to quickly reach out to let you know that, basically, the meeting with Priya has been moved to 4 pm on Friday."
        let result = try await engine.respond(
            to: AssistantInvocation(command: "make this much shorter"),
            context: .empty, recentText: ["Unrelated earlier dictation"], selection: source
        )
        XCTAssertLessThan(result.count, source.count, result)
        XCTAssertTrue(result.contains("4") && result.contains("Friday"), result)
        XCTAssertFalse(result.contains("Unrelated"), result)
    }
}

final class DictationInsightsTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return value
    }

    private func record(daysAgo: Int, words: Int, seconds: Double?, now: Date, failure: String? = nil) -> DictationRecord {
        DictationRecord(
            createdAt: calendar.date(byAdding: .day, value: -daysAgo, to: now)!,
            rawText: "", enhancedText: Array(repeating: "word", count: words).joined(separator: " "),
            mode: .general, localeIdentifier: "en-US", engine: "test", latencyMilliseconds: 1,
            audioSeconds: seconds, failure: failure
        )
    }

    func testFiguresComeOnlyFromDeliveredDictations() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let value = DictationInsights(records: [
            record(daysAgo: 1, words: 120, seconds: 60, now: now),
            record(daysAgo: 2, words: 80, seconds: nil, now: now),
            record(daysAgo: 0, words: 500, seconds: 60, now: now, failure: "lost")
        ], now: now, calendar: calendar)
        XCTAssertEqual(value.totalWords, 200)
        XCTAssertEqual(value.wordsToday, 0)
        XCTAssertEqual(value.wordsPerMinute, 120)
        XCTAssertEqual(value.secondsSaved, 120, accuracy: 0.01)
        XCTAssertEqual(value.streak, 2)
        XCTAssertEqual(value.dailyWords.count, 28)
        XCTAssertEqual(Array(value.dailyWords.suffix(3)), [80, 120, 0])
    }

    func testEmptyHistoryAndHindiWordCount() {
        let value = DictationInsights(records: [])
        XCTAssertEqual(value.streak, 0)
        XCTAssertNil(value.wordsPerMinute)
        XCTAssertEqual(DictationInsights.wordCount("मेरा नाम आशा है"), 4)
    }
}

final class ShortcutCancellationTests: XCTestCase {
    func testHeldKeyUsedInAShortcutIsNotDictation() {
        var state = ControlHotkeyStateMachine()
        XCTAssertFalse(state.shouldCancel(onKeyCode: 8))
        _ = state.handleControlTransition(isDown: true)
        XCTAssertTrue(state.shouldCancel(onKeyCode: 8))
        state.finish()
        XCTAssertNil(state.handleControlTransition(isDown: false))
        XCTAssertEqual(state.handleControlTransition(isDown: true), .begin)
    }

    func testTypingIsAllowedHandsFreeButEscapeCancels() {
        var state = ControlHotkeyStateMachine()
        _ = state.handleControlTransition(isDown: true)
        _ = state.handleControlTransition(isDown: false)
        _ = state.handleControlTransition(isDown: true)
        XCTAssertFalse(state.shouldCancel(onKeyCode: 8))
        XCTAssertTrue(state.shouldCancel(onKeyCode: ControlHotkeyStateMachine.escapeKeyCode))
    }

    @MainActor
    func testMonitorReportsCancelOnceAndNeverEnds() {
        let monitor = ControlHotkeyMonitor()
        var cancelled = 0, ended = 0
        monitor.onCancel = { cancelled += 1 }
        monitor.onEnd = { ended += 1 }
        monitor.handleCGEvent(type: .flagsChanged, flags: .maskControl, keyCode: 59)
        monitor.handleKeyDown(8)
        monitor.handleKeyDown(8)
        monitor.handleCGEvent(type: .flagsChanged, flags: [], keyCode: 59)
        XCTAssertEqual(cancelled, 1)
        XCTAssertEqual(ended, 0)
        monitor.stop()
    }
}

@MainActor
final class FailedDictationTests: XCTestCase {
    func testWordsAndRealSpeechAreKept() {
        func keep(_ error: Error, _ text: String = "", _ seconds: Double = 5, _ peak: Float = 0.5, command: Bool = false) -> Bool {
            AppModel.shouldKeepFailure(error, transcript: text, seconds: seconds, peakLevel: peak, isCommand: command)
        }
        XCTAssertTrue(keep(AirScribeError.insertionNotVerified, "hello", 0.5, 0))
        XCTAssertTrue(keep(AirScribeError.emptyTranscription))
        XCTAssertFalse(keep(AirScribeError.emptyTranscription, "", 0.8), "an accidental tap")
        XCTAssertFalse(keep(AirScribeError.emptyTranscription, "", 30, 0.01), "silence")
        XCTAssertFalse(keep(AirScribeError.secureInputActive, "hunter2"), "a password must never be saved")
        XCTAssertFalse(keep(AirScribeError.insertionNotVerified, "make this shorter", command: true))
    }

    func testOldHistoryLoadsAndRecordingsExpireWithoutLosingText() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "AirScribeTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: "AirScribe")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Exactly the fields version 1.0 wrote.
        try Data(#"[{"id":"6B29FC40-CA47-1067-B31D-00DD010662DA","createdAt":"2026-07-24T10:00:00Z","rawText":"old","enhancedText":"Old.","mode":"General","localeIdentifier":"en-US","engine":"x","latencyMilliseconds":5}]"#.utf8)
            .write(to: folder.appending(path: "history.json"))
        let store = HistoryStore(applicationSupportRoot: root)
        XCTAssertNil(store.lastError)
        XCTAssertEqual(store.records.first?.enhancedText, "Old.")

        func add(_ text: String, failure: String?) throws -> URL {
            let url = try store.newAudioURL()
            try store.add(DictationRecord(
                createdAt: Date(timeIntervalSinceNow: -864_000), rawText: text, enhancedText: text, mode: .general,
                localeIdentifier: "en-US", engine: "x", latencyMilliseconds: 1, audioPath: url.path, failure: failure
            ))
            return url
        }
        let delivered = try add("delivered", failure: nil)
        let failed = try add("", failure: "engine stopped")
        store.removeAudio(olderThan: Date(timeIntervalSinceNow: -604_800))
        XCTAssertFalse(FileManager.default.fileExists(atPath: delivered.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: failed.path), "a failed dictation is only its audio")
        XCTAssertEqual(store.records.count, 3)

        let record = store.records.first { $0.failure != nil }!
        try store.update(DictationRecord(
            id: record.id, createdAt: record.createdAt, rawText: "found", enhancedText: "Found.", mode: .general,
            localeIdentifier: "en-US", engine: "x", latencyMilliseconds: 1, audioPath: record.audioPath
        ))
        XCTAssertNil(HistoryStore(applicationSupportRoot: root).records.first { $0.id == record.id }?.failure)
    }
}

final class AudioFileReaderTests: XCTestCase {
    func testStereoFileIsConvertedInFullForBothSampleFormats() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeTone(to: url, seconds: 3)
        for format in [
            AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!,
            AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
        ] {
            var frames = 0
            let seconds = try await AudioFileReader.feed(url, format: format) { frames += Int($0.frameLength) }
            XCTAssertEqual(seconds, 3, accuracy: 0.05)
            XCTAssertEqual(Double(frames), 48_000, accuracy: 800)
        }
    }

    func testAFileWithoutAudioIsRefused() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).txt")
        try Data("not audio".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            try await AudioFileReader.feed(url, format: AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!) { _ in }
            XCTFail("a text file must not be accepted")
        } catch {}
    }

    private func writeTone(to url: URL, seconds: Double) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(44_100 * seconds))!
        buffer.frameLength = buffer.frameCapacity
        for frame in 0 ..< Int(buffer.frameLength) {
            for channel in 0 ..< 2 { buffer.floatChannelData![channel][frame] = sin(Float(frame) * 0.06) * 0.4 }
        }
        try file.write(from: buffer)
    }
}

final class SpokenLanguageTests: XCTestCase {
    func testListHasNoDuplicatesAndKeepsAnUnknownSavedLocale() {
        let ids = SpokenLanguage.choices(including: "auto").map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(ids.first, "auto")
        XCTAssertTrue(ids.contains("hi-IN"))
        XCTAssertEqual(SpokenLanguage.choices(including: "ta-IN").last?.id, "ta-IN")
    }
}

@MainActor
final class FileTranscriptionTests: XCTestCase {
    /// Runs the real system engine on synthetic speech, start to finish.
    func testSpokenFileIsTranscribedInFullWithPunctuation() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).aiff")
        defer { try? FileManager.default.removeItem(at: url) }
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/say")
        process.arguments = ["-v", "Samantha", "-o", url.path,
            "The first garden opens in spring. Visitors can walk around the lake. The last train leaves at midnight."]
        do { try process.run() } catch { throw XCTSkip("Speech synthesis is unavailable.") }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw XCTSkip("Speech synthesis is unavailable.") }

        let session: any TranscriptionSession
        do {
            session = try await AppleDictationEngine().makeSession(
                locale: Locale(identifier: "en-US"), context: nil, punctuates: true, partialResult: { _ in }
            )
        } catch { throw XCTSkip("System speech is unavailable: \(error.localizedDescription)") }
        let seconds = try await AudioFileReader.feed(
            url, format: session.requiredAudioFormat, onBuffer: session.append
        )
        let text = try await session.finish()
        XCTAssertGreaterThan(seconds, 4)
        XCTAssertTrue(text.localizedCaseInsensitiveContains("first garden"), "opening words are missing: \(text)")
        XCTAssertTrue(text.localizedCaseInsensitiveContains("midnight"), "closing words are missing: \(text)")
        XCTAssertGreaterThanOrEqual(text.filter { $0 == "." }.count, 2, text)
    }
}
