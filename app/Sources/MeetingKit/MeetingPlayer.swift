import AVFAudio
import Combine
import Foundation

/// Plays both tracks of a meeting as one recording.
@MainActor
final class MeetingPlayer: ObservableObject {
    @Published private(set) var time: TimeInterval = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var recordID: UUID?
    @Published private(set) var message: String?
    private(set) var duration: TimeInterval = 0

    private var players: [AVAudioPlayer] = []
    private var ticker: AnyCancellable?

    func load(_ record: MeetingRecord) {
        guard recordID != record.id else { return }
        stop()
        recordID = record.id
        players = [record.microphoneAudioPath, record.systemAudioPath].compactMap { path in
            guard let path else { return nil }
            return try? AVAudioPlayer(contentsOf: URL(filePath: path))
        }
        duration = players.map(\.duration).max() ?? 0
    }

    var hasAudio: Bool { !players.isEmpty }

    func toggle() {
        isPlaying ? pause() : play(from: time >= duration - 0.2 ? 0 : time)
    }

    func seek(to value: TimeInterval) {
        time = min(max(value, 0), duration)
        if isPlaying { play(from: time) }
    }

    func play(from start: TimeInterval) {
        guard hasAudio else { message = "The recording for this meeting is missing."; return }
        time = min(max(start, 0), duration)
        // A shared start time keeps the two tracks in step.
        let begin = (players.first?.deviceCurrentTime ?? 0) + 0.05
        for player in players {
            player.pause()
            guard time < player.duration else { continue }
            player.currentTime = time
            player.play(atTime: begin)
        }
        isPlaying = true
        ticker = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func pause() {
        players.forEach { $0.pause() }
        isPlaying = false
        ticker = nil
    }

    func stop() {
        pause()
        players = []
        recordID = nil
        message = nil
        time = 0
        duration = 0
    }

    private func tick() {
        guard let longest = players.max(by: { $0.duration < $1.duration }) else { return }
        if longest.isPlaying { time = longest.currentTime } else { pause(); time = duration }
    }
}
