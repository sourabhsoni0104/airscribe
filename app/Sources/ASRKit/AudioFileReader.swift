@preconcurrency import AVFoundation
import Foundation

/// Feeds a saved recording, or any audio or video file, into a transcription
/// session exactly as if it had been spoken.
enum AudioFileReader {
    enum ReadError: LocalizedError {
        case noAudio
        case unreadable(String)

        var errorDescription: String? {
            switch self {
            case .noAudio: "This file has no audio track."
            case let .unreadable(reason): "This file could not be read: \(reason)"
            }
        }
    }

    /// Reads the whole file, returning its duration in seconds.
    @discardableResult
    static func feed(
        _ url: URL,
        format: AVAudioFormat,
        progress: (@Sendable (Double) -> Void)? = nil,
        onBuffer: (AVAudioPCMBuffer) -> Void
    ) async throws -> Double {
        let asset = AVURLAsset(url: url)
        let tracks: [AVAssetTrack]
        let duration: Double
        do {
            tracks = try await asset.loadTracks(withMediaType: .audio)
            duration = try await asset.load(.duration).seconds
        } catch {
            throw ReadError.unreadable(error.localizedDescription)
        }
        guard !tracks.isEmpty else { throw ReadError.noAudio }

        let description = format.streamDescription.pointee
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: Int(format.channelCount),
            AVLinearPCMBitDepthKey: Int(description.mBitsPerChannel),
            AVLinearPCMIsFloatKey: description.mFormatFlags & kAudioFormatFlagIsFloat != 0,
            AVLinearPCMIsNonInterleaved: !format.isInterleaved,
            AVLinearPCMIsBigEndianKey: false
        ])
        let reader = try AVAssetReader(asset: asset)
        guard reader.canAdd(output) else { throw ReadError.unreadable("unsupported audio format") }
        reader.add(output)
        guard reader.startReading() else {
            throw ReadError.unreadable(reader.error?.localizedDescription ?? "unknown error")
        }

        var frames: Int64 = 0
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            let count = CMSampleBufferGetNumSamples(sample)
            guard count > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else { continue }
            buffer.frameLength = AVAudioFrameCount(count)
            guard CMSampleBufferCopyPCMDataIntoAudioBufferList(
                sample, at: 0, frameCount: Int32(count), into: buffer.mutableAudioBufferList
            ) == noErr else { throw ReadError.unreadable("a section of audio is damaged") }
            onBuffer(buffer)
            frames += Int64(count)
            if duration > 0 { progress?(min(1, Double(frames) / format.sampleRate / duration)) }
            await Task.yield()
        }
        guard reader.status == .completed else {
            throw ReadError.unreadable(reader.error?.localizedDescription ?? "unknown error")
        }
        guard frames > 0 else { throw ReadError.noAudio }
        return Double(frames) / format.sampleRate
    }
}
