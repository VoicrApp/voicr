import AVFoundation
import Foundation

/// Creates and removes only Voicr-owned temporary recording files.
///
/// A stopped recording is intentionally kept while transcription reads it, then
/// discarded by `AppState`. Files surviving a crash or forced quit are recovered
/// at the next launch by `discardAbandoned()`.
enum TemporaryRecordingFiles {
    static let filenamePrefix = "voicr_recording_"

    static func makeURL(
        in directory: URL = FileManager.default.temporaryDirectory
    ) -> URL {
        directory.appendingPathComponent(
            "\(filenamePrefix)\(UUID().uuidString.lowercased()).m4a"
        )
    }

    static func isManaged(_ url: URL) -> Bool {
        url.lastPathComponent.hasPrefix(filenamePrefix)
            && url.pathExtension.lowercased() == "m4a"
    }

    @discardableResult
    static func discard(
        _ url: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        guard isManaged(url) else {
            Log.recording.error(
                "Temporary recording cleanup rejected unmanaged path: \(url.path, privacy: .public)"
            )
            return false
        }
        guard fileManager.fileExists(atPath: url.path) else { return true }
        do {
            try fileManager.removeItem(at: url)
            Log.recording.debug(
                "Temporary recording deleted: \(url.lastPathComponent, privacy: .public)"
            )
            return true
        } catch {
            Log.recording.error(
                "Temporary recording deletion failed for \(url.path, privacy: .public): \(error)"
            )
            return false
        }
    }

    /// Removes recordings owned by a previous process. This runs once, before
    /// hotkeys are installed, so no current recording can match these files.
    @discardableResult
    static func discardAbandoned(
        in directory: URL = FileManager.default.temporaryDirectory,
        fileManager: FileManager = .default
    ) -> Int {
        let candidates: [URL]
        do {
            candidates = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
        } catch {
            Log.recording.error(
                "Could not inspect temporary directory for abandoned recordings: \(error)"
            )
            return 0
        }

        var removed = 0
        for url in candidates where isManaged(url) {
            let isRegularFile = (try? url.resourceValues(
                forKeys: [.isRegularFileKey]
            ).isRegularFile) == true
            guard isRegularFile else { continue }
            if discard(url, fileManager: fileManager) { removed += 1 }
        }
        if removed > 0 {
            Log.recording.notice(
                "Removed \(removed, privacy: .public) abandoned temporary recording(s)"
            )
        }
        return removed
    }
}

/// Owns a stopped recording while it is being transcribed. Every return and
/// thrown-error path releases the same lease, rather than duplicating cleanup.
final class TemporaryRecordingLease {
    let url: URL
    private let fileManager: FileManager
    private(set) var isDiscarded = false

    init(url: URL, fileManager: FileManager = .default) {
        self.url = url
        self.fileManager = fileManager
    }

    @discardableResult
    func discard() -> Bool {
        guard !isDiscarded else { return true }
        let removed = TemporaryRecordingFiles.discard(url, fileManager: fileManager)
        if removed { isDiscarded = true }
        return removed
    }

    deinit {
        discard()
    }
}

/// Service responsible for audio recording
actor RecordingService {
    private var audioRecorder: AVAudioRecorder?
    private var recordingURL: URL?
    private var recordingStartTime: Date?
    private var peakAmplitude: Float = 0
    private var meteringTimer: Task<Void, Never>?

    enum RecordingError: LocalizedError {
        case microphonePermissionDenied
        case microphoneUnavailable
        case recordingInProgress
        case noRecordingInProgress
        case recordingFailed(String)
        case fileNotFound

        var errorDescription: String? {
            switch self {
            case .microphonePermissionDenied:
                return String(localized: "error_mic_permission_denied")
            case .microphoneUnavailable:
                return String(localized: "error_mic_unavailable")
            case .recordingInProgress:
                return "Recording is already in progress."
            case .noRecordingInProgress:
                return "No recording in progress."
            case .recordingFailed(let reason):
                return "Recording failed: \(reason)"
            case .fileNotFound:
                return "Recording file not found."
            }
        }
    }

    // MARK: - Permission

    func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    func hasMicrophonePermission() -> Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    // MARK: - Warmup

    /// Primes CoreAudio so the first real recording starts instantly. On a cold
    /// app launch, AVAudioRecorder's first record() can take 0.5–2s to activate
    /// the input device; calling prepareToRecord() once at launch moves that
    /// cost out of the user-visible path.
    func warmUp() {
        guard hasMicrophonePermission() else { return }
        guard AVCaptureDevice.default(for: .audio) != nil else { return }

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("voicr_warmup.m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            AVEncoderBitRateKey: 128000
        ]
        do {
            let recorder = try AVAudioRecorder(url: tempURL, settings: settings)
            _ = recorder.prepareToRecord()
            try? FileManager.default.removeItem(at: tempURL)
        } catch {
            Log.recording.debug("warmUp failed: \(error)")
        }
    }

    // MARK: - Recording

    func startRecording() async throws -> URL {
        // Check if already recording
        guard audioRecorder == nil else {
            throw RecordingError.recordingInProgress
        }

        // Check permission
        if !hasMicrophonePermission() {
            let granted = await requestMicrophonePermission()
            if !granted {
                throw RecordingError.microphonePermissionDenied
            }
        }

        // Check if a microphone device is available
        guard AVCaptureDevice.default(for: .audio) != nil else {
            throw RecordingError.microphoneUnavailable
        }

        // Create temp file URL
        let url = TemporaryRecordingFiles.makeURL()
        recordingURL = url

        // Note: macOS doesn't use AVAudioSession - the system handles audio routing automatically

        // Recording settings (m4a, AAC, 44.1kHz, 128kbps)
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            AVEncoderBitRateKey: 128000
        ]

        do {
            // Create and start recorder
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.isMeteringEnabled = true

            guard recorder.record() else {
                throw RecordingError.recordingFailed("Failed to start recording")
            }

            audioRecorder = recorder
            recordingStartTime = Date()
            peakAmplitude = 0

            // Start metering timer to track peak amplitude
            meteringTimer = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard !Task.isCancelled else { break }
                    recorder.updateMeters()
                    let amp = pow(10, recorder.averagePower(forChannel: 0) / 20)
                    if amp > peakAmplitude {
                        peakAmplitude = amp
                    }
                }
            }

            return url
        } catch {
            // AVAudioRecorder can create a 28-byte container before either its
            // initializer or record() reports failure. Never leave that stub.
            audioRecorder?.stop()
            audioRecorder = nil
            recordingURL = nil
            recordingStartTime = nil
            meteringTimer?.cancel()
            meteringTimer = nil
            TemporaryRecordingFiles.discard(url)
            throw error
        }
    }

    func stopRecording() async throws -> URL {
        guard let recorder = audioRecorder, let url = recordingURL else {
            throw RecordingError.noRecordingInProgress
        }

        // Cancel metering. Recording duration is intentionally unlimited and
        // ends only when the user releases FN or recording is canceled.
        meteringTimer?.cancel()
        meteringTimer = nil

        // Stop recording
        recorder.stop()
        audioRecorder = nil
        recordingURL = nil
        recordingStartTime = nil

        // Verify file exists
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw RecordingError.fileNotFound
        }

        return url
    }

    func cancelRecording() async {
        meteringTimer?.cancel()
        meteringTimer = nil

        audioRecorder?.stop()

        // recordingURL may exist even if AVAudioRecorder initialization or
        // startup was interrupted. Its cleanup must not depend on the recorder.
        if let url = recordingURL {
            TemporaryRecordingFiles.discard(url)
        }

        audioRecorder = nil
        recordingURL = nil
        recordingStartTime = nil
    }

    // MARK: - Metering

    func getCurrentAmplitude() -> Float {
        guard let recorder = audioRecorder else { return 0 }
        recorder.updateMeters()
        // Convert dB to linear (0-1 range)
        let dB = recorder.averagePower(forChannel: 0)
        return pow(10, dB / 20)
    }

    func getRecordingDuration() -> TimeInterval {
        guard let startTime = recordingStartTime else { return 0 }
        return Date().timeIntervalSince(startTime)
    }

    var isRecording: Bool {
        audioRecorder?.isRecording ?? false
    }

    /// Returns true if the last recording had no meaningful audio.
    /// Threshold ~0.01 linear ≈ -40dB, well below normal speech.
    func wasLastRecordingSilent() -> Bool {
        return peakAmplitude < 0.01
    }
}
