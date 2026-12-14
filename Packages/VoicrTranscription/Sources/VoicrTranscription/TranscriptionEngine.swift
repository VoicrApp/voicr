import Foundation
import VoicrCore

/// The two on-device transcription engines Voicr 3.0 ships.
///
/// Raw values are persisted in `UserDefaults` under
/// `TranscriptionSettingsKeys.engine`, so they must stay stable across builds.
public enum TranscriptionEngine: String, CaseIterable, Sendable, Identifiable {
    /// Apple's `SpeechAnalyzer` + `SpeechTranscriber` (macOS 26+). No download,
    /// ~10 locales, no auto-detection, no translation.
    case appleSpeech

    /// WhisperKit Core ML models. macOS 14+, 100 languages on the multilingual
    /// variants and automatic speak-X-get-English translation (including source
    /// detection in that mode) — at the cost of a 460 MB – 3 GB model download.
    case whisperKit

    public var id: String { rawValue }

    /// Whether this Mac can run the engine at all. Apple's engine needs
    /// macOS 26; WhisperKit runs everywhere we ship.
    public var isSupportedOnThisMac: Bool {
        switch self {
        case .appleSpeech: SystemProfile.hasMacOS26
        case .whisperKit: true
        }
    }

    /// The engine used when nothing has been chosen yet. WhisperKit — it is the
    /// only engine available on every supported Mac, and onboarding always makes
    /// the user choose explicitly before dictation is possible.
    public static let fallback: TranscriptionEngine = .whisperKit
}

/// `UserDefaults` keys the onboarding + Settings UI writes and the router reads.
/// Centralized so no other file spells them out.
public enum TranscriptionSettingsKeys {
    public static let engine = "voicr.transcription.engine"
    public static let whisperModel = "voicr.transcription.whisperModel"
}
