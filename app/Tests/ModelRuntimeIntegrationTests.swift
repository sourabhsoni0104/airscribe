import AVFAudio
import XCTest
import Qwen3ASR
@testable import AirScribe

@MainActor
final class ModelRuntimeIntegrationTests: XCTestCase {
    func testAvailableIntelligenceResolvesPhraseCorrectionFromOriginalSpeech() async throws {
        let enhancer = FoundationTextEnhancer()
        guard enhancer.isAvailable else { throw XCTSkip("Apple Intelligence is unavailable.") }
        let original = "Use the main branch, no wait, the staging branch."
        let draft = BasicTextEnhancer().enhance(original, mode: .general)
        let result = try await enhancer.enhance(draft, mode: .general, originalDictation: original)
        XCTAssertTrue(result.localizedCaseInsensitiveContains("staging"), result)
        XCTAssertFalse(result.localizedCaseInsensitiveContains("main"), result)
    }

    func testAvailableIntelligencePreservesCodeAndLiteralSymbols() async throws {
        let enhancer = FoundationTextEnhancer()
        guard enhancer.isAvailable else { throw XCTSkip("Apple Intelligence is unavailable.") }
        let code = try await enhancer.enhance("let itemCount = 5;", mode: .code,
            originalDictation: "let camel case item count equals five semicolon")
        XCTAssertEqual(code, "let itemCount = 5;")
        let words = try await enhancer.enhance("Print the words question mark.", mode: .general)
        XCTAssertTrue(words.localizedCaseInsensitiveContains("question mark"), words)
        XCTAssertFalse(words.contains("?"), words)
    }

    private struct AccuracyCorpus: Decodable {
        let fixtures: [Fixture]
        let maximumWordErrorRate: Double
        let comparisonModels: [ComparisonModel]?
        let evaluatePolish: Bool?

        struct Fixture: Decodable {
            let id: String
            let audioPath: String
            let reference: String
            let language: String?
            let context: String?
            let expectedCode: String?
            let stress: Bool?
            let vocabulary: [String]?
        }

        struct ComparisonModel: Decodable {
            let id: String
            let directory: String
        }
    }

    private struct AccuracyResult: Encodable {
        let model: String
        let fixtureID: String
        let reference: String
        let transcript: String
        let wordErrors: Int
        let referenceWords: Int
        let inferenceSeconds: Double
        let expectedCode: String?
        let formattedCode: String?
        let polishedCode: String?
        let polishSeconds: Double?
        let polishError: String?
        let stress: Bool
    }

    /// Optional local benchmark. A fixed manifest makes the same recordings
    /// repeatable across model changes; no recording or model is downloaded here.
    func testLocalAccuracyCorpus() async throws {
        let manifest = URL(filePath: "/tmp/airscribe-accuracy/manifest.json")
        guard FileManager.default.fileExists(atPath: manifest.path) else {
            throw XCTSkip("Run Scripts/make-accuracy-fixtures.py to enable the ASR accuracy corpus.")
        }
        let corpus = try JSONDecoder().decode(AccuracyCorpus.self, from: Data(contentsOf: manifest))
        XCTAssertFalse(corpus.fixtures.isEmpty)
        let manager = ModelManager()
        guard let profile = manager.availableProfile else { throw XCTSkip("Install the speech model first.") }
        let directory = manager.directory(for: profile)
        try ModelManager.validateInstallation(in: directory, profile: profile)
        let models = [AccuracyCorpus.ComparisonModel(id: profile.modelID, directory: directory.path)]
            + (corpus.comparisonModels ?? [])
        let enhancer = FoundationTextEnhancer()
        let evaluatePolish = corpus.evaluatePolish != false && enhancer.isAvailable
        var results: [AccuracyResult] = []
        for configuration in models {
            let model = try await Qwen3ASRModel.fromPretrained(
                modelId: configuration.id, cacheDir: URL(filePath: configuration.directory), offlineMode: true
            )
            var totalErrors = 0
            var totalWords = 0
            var totalSeconds = 0.0
            var proseErrors = 0
            var proseWords = 0
            var codeCount = 0
            var formattedExact = 0
            var polishedExact = 0
            for fixture in corpus.fixtures {
                let audio = try Self.readAudio(at: URL(filePath: fixture.audioPath))
                let start = ContinuousClock.now
                let transcript = model.transcribe(audio: audio.samples, sampleRate: audio.sampleRate,
                    language: QwenLanguageHint.canonicalName(for: fixture.language), context: fixture.context)
                let elapsed = start.duration(to: .now)
                let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
                let score = Self.wordErrors(reference: fixture.reference, hypothesis: transcript)
                totalErrors += score.errors
                totalWords += score.words
                totalSeconds += seconds
                if fixture.expectedCode == nil {
                    proseErrors += score.errors
                    proseWords += score.words
                }
                print("ASR_BENCH model=\(configuration.id) case=\(fixture.id) errors=\(score.errors)/\(score.words) seconds=\(String(format: "%.2f", seconds)) text=\(transcript)")
                var formattedCode: String?
                var polishedCode: String?
                var polishSeconds: Double?
                var polishError: String?
                if let expected = fixture.expectedCode {
                    let code = BasicTextEnhancer().enhance(transcript, mode: .code, vocabulary: fixture.vocabulary ?? [])
                    formattedCode = code
                    codeCount += 1
                    if code == expected { formattedExact += 1 }
                    print("CODE_BENCH model=\(configuration.id) case=\(fixture.id) stress=\(fixture.stress ?? false) exact=\(code == expected) code=\(code)")
                    if evaluatePolish {
                        let polishStart = ContinuousClock.now
                        do {
                            polishedCode = try await enhancer.enhance(code, mode: .code, originalDictation: transcript)
                        } catch {
                            // The app keeps the deterministic draft if local
                            // intelligence fails. Report that failure separately.
                            polishedCode = code
                            polishError = error.localizedDescription
                        }
                        let duration = polishStart.duration(to: .now).components
                        polishSeconds = Double(duration.seconds) + Double(duration.attoseconds) / 1e18
                        if polishedCode == expected { polishedExact += 1 }
                        print("CODE_POLISH_BENCH model=\(configuration.id) case=\(fixture.id) exact=\(polishedCode == expected) code=\(polishedCode ?? code)")
                    }
                    // Every evaluated model must meet the same ordinary-code
                    // target. Report stress cases without hiding their failures.
                    if fixture.stress != true {
                        XCTAssertEqual(code, expected, fixture.id)
                        if let polishedCode { XCTAssertEqual(polishedCode, expected, "Polished: " + fixture.id) }
                    }
                }
                results.append(AccuracyResult(model: configuration.id, fixtureID: fixture.id,
                    reference: fixture.reference, transcript: transcript, wordErrors: score.errors,
                    referenceWords: score.words, inferenceSeconds: seconds, expectedCode: fixture.expectedCode,
                    formattedCode: formattedCode, polishedCode: polishedCode, polishSeconds: polishSeconds,
                    polishError: polishError, stress: fixture.stress ?? false))
            }
            let rate = Double(totalErrors) / Double(max(totalWords, 1))
            print("ASR_BENCH_TOTAL model=\(configuration.id) WER=\(String(format: "%.4f", rate)) seconds=\(String(format: "%.2f", totalSeconds))")
            print("CODE_BENCH_TOTAL model=\(configuration.id) formatted=\(formattedExact)/\(codeCount) polished=\(evaluatePolish ? String(polishedExact) : "unavailable")/\(codeCount)")
            // Spoken-code normalization (e.g. parentheses/parenthesis or
            // CamelCase/camel case) makes raw WER misleading. Code is scored
            // by exact output above. Difficult probes remain visible in the
            // report, but are not claimed as supported regression fixtures.
            let proseRate = Double(proseErrors) / Double(max(proseWords, 1))
            XCTAssertLessThanOrEqual(proseRate, corpus.maximumWordErrorRate, configuration.id)
            // Save machine-readable evidence even when accuracy assertions fail.
            // Recordings and model paths stay in the optional local manifest.
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(results).write(to: manifest.deletingLastPathComponent().appending(path: "results.json"), options: .atomic)
        }
    }

    func testWordErrorMetricCountsInsertionsDeletionsAndSubstitutions() {
        XCTAssertEqual(Self.wordErrors(reference: "Keep the original file", hypothesis: "keep a file now").errors, 3)
        XCTAssertEqual(Self.wordErrors(reference: "Hello, AirScribe!", hypothesis: "hello airscribe").errors, 0)
    }

    private static func wordErrors(reference: String, hypothesis: String) -> (errors: Int, words: Int) {
        func tokens(_ value: String) -> [String] {
            value.lowercased().matches(of: /[\p{L}\p{N}]+(?:['’][\p{L}\p{N}]+)*/)
                .map { String($0.output).replacingOccurrences(of: "’", with: "'") }
        }
        let expected = tokens(reference)
        let actual = tokens(hypothesis)
        var previous = Array(0...actual.count)
        for (i, word) in expected.enumerated() {
            var current = [i + 1]
            for (j, other) in actual.enumerated() {
                current.append(min(previous[j + 1] + 1, current[j] + 1, previous[j] + (word == other ? 0 : 1)))
            }
            previous = current
        }
        return (previous[actual.count], expected.count)
    }

    private static func readAudio(at url: URL) throws -> (samples: [Float], sampleRate: Int) {
        let file = try AVAudioFile(forReading: url)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat,
            frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let channels = try XCTUnwrap(buffer.floatChannelData)
        let count = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        var samples = [Float](repeating: 0, count: count)
        for channel in 0..<channelCount {
            for frame in 0..<count { samples[frame] += channels[channel][frame] / Float(channelCount) }
        }
        return (samples, Int(buffer.format.sampleRate.rounded()))
    }

    func testInstalledModelTranscribesSpeechFixture() async throws {
        let fixture = URL(filePath: "/tmp/airscribe-runtime-test.aiff")
        guard FileManager.default.fileExists(atPath: fixture.path) else {
            throw XCTSkip("Generate the local speech fixture before running the model integration test.")
        }

        let manager = ModelManager()
        guard let profile = manager.availableProfile else {
            throw XCTSkip("AirScribe Models are not installed on this Mac.")
        }

        let file = try AVAudioFile(forReading: fixture)
        let frameCapacity = AVAudioFrameCount(file.length)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frameCapacity)!
        try file.read(into: buffer)
        guard let channelData = buffer.floatChannelData else {
            XCTFail("Speech fixture is not PCM float audio.")
            return
        }

        let frameCount = Int(buffer.frameLength)
        let channelCount = max(Int(buffer.format.channelCount), 1)
        var samples = [Float](repeating: 0, count: frameCount)
        for channel in 0 ..< channelCount {
            for frame in 0 ..< frameCount {
                samples[frame] += channelData[channel][frame] / Float(channelCount)
            }
        }

        let runtime = QwenASRRuntime(modelDirectory: manager.directory(for: profile), profile: profile)
        let result = try await runtime.transcribe(
            samples: samples,
            sampleRate: Int(buffer.format.sampleRate.rounded()),
            language: "en",
            context: "AirScribe"
        )
        XCTAssertFalse(result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCTAssertTrue(result.localizedCaseInsensitiveContains("AirScribe") || result.localizedCaseInsensitiveContains("private"))
    }
}
