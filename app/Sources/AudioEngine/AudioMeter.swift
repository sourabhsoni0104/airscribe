import Foundation

/// Recent microphone levels for the live waveform.
///
/// Separate from `AppModel` because levels arrive about 45 times a second, and
/// publishing them there re-rendered the menu and every open window each time.
@MainActor
final class AudioMeter: ObservableObject {
    static let capacity = 44

    @Published private(set) var levels = [Float](repeating: 0, count: capacity)
    /// Loudest level in this recording, used to tell silence from failure.
    private(set) var peak: Float = 0

    func add(_ level: Float) {
        peak = max(peak, level)
        levels.removeFirst()
        levels.append(level)
    }

    func reset() {
        peak = 0
        levels = [Float](repeating: 0, count: Self.capacity)
    }
}
