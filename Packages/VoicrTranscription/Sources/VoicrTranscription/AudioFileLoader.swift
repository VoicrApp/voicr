import Foundation
// AVFoundation's PCM buffer types predate Sendable. The converter callback
// below is `@Sendable` but runs synchronously on the calling thread, so the
// capture is safe; `@preconcurrency` keeps that from being a warning.
@preconcurrency import AVFoundation
import VoicrCore

/// Decodes a recorded audio file into the 16 kHz mono Float32 sample array
/// Whisper expects.
///
/// Voicr records m4a/AAC at 44.1 kHz; Whisper wants 16 kHz mono PCM. Doing the
/// conversion here — with plain AVFoundation rather than a WhisperKit helper —
/// keeps the dependency surface small and makes it unit-testable against real
/// fixture files.
enum AudioFileLoader {
    static let whisperSampleRate: Double = 16_000

    /// How many frames to pull per read. Large enough that a two-minute
    /// recording is a handful of iterations, small enough not to spike memory.
    private static let chunkFrames: AVAudioFrameCount = 32_768

    /// Reads `url` and returns its samples as 16 kHz mono Float32.
    ///
    /// Throws `EngineError.transcriptionFailed` if the file can't be opened or
    /// converted — the caller treats that like any engine failure, since from the
    /// user's side a corrupt recording and a broken decoder look the same.
    static func loadMono16k(url: URL) throws -> [Float] {
        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: url)
        } catch {
            throw EngineError.transcriptionFailed(reason: "Could not open recording: \(error.localizedDescription)")
        }

        let sourceFormat = file.processingFormat
        let totalFrames = file.length
        guard totalFrames > 0 else { return [] }

        let isAlreadyTarget = sourceFormat.sampleRate == whisperSampleRate
            && sourceFormat.channelCount == 1
            && sourceFormat.commonFormat == .pcmFormatFloat32

        var converter: AVAudioConverter?
        var targetFormat: AVAudioFormat?
        if !isAlreadyTarget {
            guard let target = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: whisperSampleRate,
                channels: 1,
                interleaved: false
            ) else {
                throw EngineError.transcriptionFailed(reason: "Could not build the 16 kHz mono format")
            }
            guard let built = AVAudioConverter(from: sourceFormat, to: target) else {
                throw EngineError.transcriptionFailed(reason: "Could not build an audio converter")
            }
            // Mix every channel into the mono result rather than keeping only the
            // first. Voicr records mono, but an aggregate or stereo input device
            // would otherwise lose half the signal.
            built.downmix = sourceFormat.channelCount > 1
            targetFormat = target
            // One converter for the whole file: it carries resampler state across
            // chunks, so no samples are lost at chunk boundaries.
            converter = built
        }

        var output: [Float] = []
        output.reserveCapacity(
            Int((Double(totalFrames) * whisperSampleRate / sourceFormat.sampleRate).rounded(.up))
        )

        // `read(into:frameCount:)` reads *up to* the requested frames — a short
        // read is not end-of-file. Loop on the file's own position instead, or a
        // recording silently loses its tail.
        while file.framePosition < totalFrames {
            guard let chunk = AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: chunkFrames) else {
                throw EngineError.transcriptionFailed(reason: "Could not allocate an input buffer")
            }
            do {
                try file.read(into: chunk, frameCount: chunkFrames)
            } catch {
                throw EngineError.transcriptionFailed(reason: "Could not read recording: \(error.localizedDescription)")
            }
            guard chunk.frameLength > 0 else { break }

            if let converter, let targetFormat {
                guard let converted = convert(chunk, using: converter, to: targetFormat) else { continue }
                append(converted, to: &output)
            } else {
                append(chunk, to: &output)
            }
        }

        // Drain the converter: a resampler holds frames internally between calls,
        // and without an explicit end-of-stream flush the last fraction of a
        // second of every dictation is lost.
        if let converter, let targetFormat {
            drain(converter, to: targetFormat, into: &output)
        }

        guard !output.isEmpty else {
            throw EngineError.transcriptionFailed(reason: "audio conversion produced no samples")
        }
        return output
    }

    /// Pulls whatever the converter still holds after the last input chunk.
    private static func drain(
        _ converter: AVAudioConverter,
        to targetFormat: AVAudioFormat,
        into output: inout [Float]
    ) {
        // Bounded so a converter that never reports end-of-stream can't spin.
        for _ in 0..<16 {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: chunkFrames) else {
                return
            }
            var error: NSError?
            let status = converter.convert(to: buffer, error: &error) { _, statusPointer in
                statusPointer.pointee = .endOfStream
                return nil
            }
            if buffer.frameLength > 0 { append(buffer, to: &output) }
            if status == .endOfStream || status == .error || buffer.frameLength == 0 { return }
        }
    }

    /// Converts one chunk, keeping the converter's state for the next one.
    private static func convert(
        _ input: AVAudioPCMBuffer,
        using converter: AVAudioConverter,
        to targetFormat: AVAudioFormat
    ) -> AVAudioPCMBuffer? {
        let ratio = targetFormat.sampleRate / input.format.sampleRate
        let capacity = AVAudioFrameCount((Double(input.frameLength) * ratio).rounded(.up)) + 1024
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
            return nil
        }

        let feeder = SingleShotInput(buffer: input)
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, statusPointer in
            feeder.next(statusPointer)
        }

        // `.inputRanDry` is the expected result when a chunk is fully consumed:
        // the converter wants more input, which the next iteration provides.
        guard status == .haveData || status == .inputRanDry, output.frameLength > 0 else {
            if let error {
                VoicrLog.transcription.error(
                    "AudioFileLoader: chunk conversion failed — \(error.localizedDescription, privacy: .public)"
                )
            }
            return nil
        }
        return output
    }

    /// Appends a buffer's channel-0 Float32 samples. Defends against the
    /// malformed-buffer case where `floatChannelData` returns a non-null outer
    /// pointer but the per-channel pointer is null.
    private static func append(_ buffer: AVAudioPCMBuffer, to output: inout [Float]) {
        guard let channelData = buffer.floatChannelData else { return }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return }
        let channel0 = channelData[0]
        guard Int(bitPattern: channel0) != 0 else {
            VoicrLog.transcription.error("AudioFileLoader: null channel pointer in a converted buffer")
            return
        }
        output.append(contentsOf: UnsafeBufferPointer(start: channel0, count: frameLength))
    }
}

/// Feeds one buffer to `AVAudioConverter` and then reports that it has run dry.
/// Boxed in a class so the `@Sendable` converter callback can mutate it without
/// tripping Swift 6 strict-concurrency checks.
private final class SingleShotInput: @unchecked Sendable {
    private let buffer: AVAudioPCMBuffer
    private var provided = false

    init(buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
    }

    func next(_ statusPointer: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        if provided {
            // `.noDataNow` (not `.endOfStream`): more chunks are coming, so the
            // converter must keep its resampler state rather than flush.
            statusPointer.pointee = .noDataNow
            return nil
        }
        provided = true
        statusPointer.pointee = .haveData
        return buffer
    }
}
