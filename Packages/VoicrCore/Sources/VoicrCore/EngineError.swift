import Foundation

/// Everything the local transcription / AI engines can fail with.
///
/// Cases carry typed values only — no embedded English. The app target maps
/// each case to a localized string for display, so the packages stay free of
/// UI copy and the string catalog stays the single source of truth.
public enum EngineError: Error, Sendable, Equatable {
    /// The selected Whisper model isn't on disk. The app sends the user to the
    /// Transcription settings (or back into onboarding) to download it.
    case modelNotDownloaded(variant: String)

    /// A model or locale asset exists but wouldn't load / initialize on this
    /// machine. `reason` is the underlying framework message, for logs.
    case engineUnavailable(engine: String, reason: String)

    /// Apple's Speech engine doesn't support this locale, and no fallback
    /// locale sharing its language code is available either.
    case localeUnsupported(locale: String)

    /// The selected engine needs a newer macOS than this Mac runs (Apple
    /// Speech and Apple Intelligence both require macOS 26).
    case needsNewerOS(minimum: String)

    /// The engine ran but produced nothing usable. Distinct from silence,
    /// which the recording layer detects before transcription is attempted.
    case emptyResult

    /// The engine threw mid-run. `reason` is the underlying message.
    case transcriptionFailed(reason: String)
}
