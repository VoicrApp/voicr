import Foundation

/// The contract both transcription engines implement.
///
/// Voicr records to a file and transcribes once — unlike MeetingMemo, which
/// streams a live meeting. So this is a one-shot, file-in / string-out contract:
/// no segments, no timestamps, no interim results.
public protocol FileTranscriber: Sendable {
    /// Loads the model / installs locale assets. Idempotent, and safe to call
    /// from startup, onboarding verification, and the transcription fallback.
    func prepare() async throws

    /// Releases any engine resources retained between dictations. Engines that
    /// only install system assets can use the default no-op implementation.
    func unload() async

    /// Transcribes `fileURL` end to end.
    ///
    /// - Parameters:
    ///   - fileURL: any format `AVAudioFile` can read (Voicr records m4a/AAC).
    ///   - language: ISO-639-1 code to lock transcription to; `nil` auto-detects
    ///     where the engine supports it (WhisperKit) or falls back to the
    ///     configured locale where it doesn't (Apple Speech).
    ///   - translateToEnglish: emit English regardless of what was spoken.
    ///     WhisperKit only; ignored by Apple Speech, which cannot translate.
    /// - Returns: the cleaned transcript, or an empty string when the audio held
    ///   no speech.
    func transcribe(
        fileURL: URL,
        language: String?,
        translateToEnglish: Bool
    ) async throws -> String
}

public extension FileTranscriber {
    func unload() async {}
}
