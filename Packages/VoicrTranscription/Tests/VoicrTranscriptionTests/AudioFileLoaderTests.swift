import Foundation
import AVFoundation
import Testing
import VoicrCore
@testable import VoicrTranscription

/// Whisper is strict about its input: 16 kHz mono Float32. Voicr records 44.1 kHz
/// AAC. A silent bug here (a truncated tail, a dropped channel) would show up as
/// mysteriously missing words, so the conversion is tested against real files.
@Suite("AudioFileLoader")
struct AudioFileLoaderTests {

    /// Writes a tone to a real audio file at the given format.
    private func makeFixture(
        sampleRate: Double,
        channels: AVAudioChannelCount,
        seconds: Double,
        fileExtension: String = "caf"
    ) throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("voicr-audio-\(UUID().uuidString).\(fileExtension)")

        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: channels,
            interleaved: false
        )!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)

        let frames = AVAudioFrameCount(sampleRate * seconds)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for channel in 0..<Int(channels) {
            let samples = buffer.floatChannelData![channel]
            for frame in 0..<Int(frames) {
                // 440 Hz sine — real signal, so a dropped channel or a truncated
                // tail is visible in the output rather than hiding in silence.
                samples[frame] = sin(2 * .pi * 440 * Float(frame) / Float(sampleRate)) * 0.5
            }
        }
        try file.write(from: buffer)
        return url
    }

    @Test("Resamples 44.1 kHz mono down to 16 kHz")
    func resamplesMono() throws {
        let url = try makeFixture(sampleRate: 44_100, channels: 1, seconds: 1)
        defer { try? FileManager.default.removeItem(at: url) }

        let samples = try AudioFileLoader.loadMono16k(url: url)

        // One second in ⇒ ~16,000 samples out. Resamplers add a little latency,
        // so allow a small margin either way.
        #expect(abs(samples.count - 16_000) < 200)
        #expect(samples.contains { abs($0) > 0.1 })
    }

    @Test("Downmixes stereo to mono")
    func downmixesStereo() throws {
        let url = try makeFixture(sampleRate: 44_100, channels: 2, seconds: 1)
        defer { try? FileManager.default.removeItem(at: url) }

        let samples = try AudioFileLoader.loadMono16k(url: url)
        #expect(abs(samples.count - 16_000) < 200)
    }

    @Test("Keeps the whole recording, not just the first chunk")
    func keepsFullDuration() throws {
        let url = try makeFixture(sampleRate: 44_100, channels: 1, seconds: 5)
        defer { try? FileManager.default.removeItem(at: url) }

        let samples = try AudioFileLoader.loadMono16k(url: url)
        #expect(abs(samples.count - 80_000) < 400)

        // The tail must carry signal — a truncating converter would leave the
        // last second as zeros.
        let tail = samples.suffix(8_000)
        #expect(tail.contains { abs($0) > 0.1 })
    }

    @Test("Audio already at 16 kHz mono passes through with every frame intact")
    func passesThroughNativeFormat() throws {
        let url = try makeFixture(sampleRate: 16_000, channels: 1, seconds: 1)
        defer { try? FileManager.default.removeItem(at: url) }

        // Compare against what the file actually holds rather than the nominal
        // duration: the fixture writer's own buffering is not what's under test —
        // the invariant is that the passthrough branch neither resamples nor
        // drops frames.
        let onDiskFrames = Int(try AVAudioFile(forReading: url).length)
        let samples = try AudioFileLoader.loadMono16k(url: url)
        #expect(samples.count == onDiskFrames)
        #expect(samples.contains { abs($0) > 0.1 })
    }

    @Test("A missing file is a typed engine error, not a crash")
    func missingFileThrows() {
        let url = URL(fileURLWithPath: "/nonexistent/voicr-\(UUID().uuidString).m4a")
        #expect(throws: EngineError.self) {
            _ = try AudioFileLoader.loadMono16k(url: url)
        }
    }

    @Test("A non-audio file is a typed engine error, not a crash")
    func garbageFileThrows() throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("voicr-garbage-\(UUID().uuidString).m4a")
        try Data("this is not audio".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(throws: EngineError.self) {
            _ = try AudioFileLoader.loadMono16k(url: url)
        }
    }
}
