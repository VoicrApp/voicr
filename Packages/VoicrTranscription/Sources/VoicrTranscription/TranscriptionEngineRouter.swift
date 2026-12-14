import Foundation
import VoicrCore

/// Resolves which engine, model and language a dictation will use.
///
/// Reads the same `UserDefaults` keys onboarding and Settings write. The
/// language is **not** read from here — it comes from Voicr's existing
/// app-level language setting, passed in — but it *is* clamped to what the
/// resolved engine can actually do (`TranscriptionLanguagePolicy`).
///
/// A resolution is captured once per dictation, so changing settings
/// mid-recording never affects an in-flight one.
public enum TranscriptionEngineRouter {
    public struct Resolution: Sendable, Equatable {
        public let engine: TranscriptionEngine
        /// The Whisper model to load. `nil` for Apple Speech.
        public let whisperVariant: WhisperVariant?
        /// The language actually used, after clamping to the engine's
        /// capabilities. Never the app's "auto" sentinel — 3.0 has no auto-detect.
        public let languageCode: String
        /// Whether the user's stored language survived the clamp. `false` means
        /// the UI should say so rather than silently transcribing in another
        /// language.
        public let isSelectedLanguageHonored: Bool
        /// Emit English regardless of what was spoken (WhisperKit only).
        public let translateToEnglish: Bool

        /// Cache identity for the runtime: two resolutions sharing a key can
        /// reuse the same loaded transcriber.
        var cacheKey: String {
            switch engine {
            case .whisperKit: "whisper:\(whisperVariant?.id ?? "none")"
            // Apple's transcriber is locale-bound, so the language is part of
            // its identity in a way the Whisper model's isn't.
            case .appleSpeech: "apple:\(languageCode)"
            }
        }
    }

    // MARK: - Stored selections

    /// The stored engine, falling back to WhisperKit when nothing is stored or
    /// the stored engine can't run on this Mac (e.g. Apple Speech on macOS 15
    /// after a downgrade or a settings file copied from another machine).
    public static func storedEngine(defaults: UserDefaults = .standard) -> TranscriptionEngine {
        let raw = defaults.string(forKey: TranscriptionSettingsKeys.engine) ?? ""
        let engine = TranscriptionEngine(rawValue: raw) ?? .fallback
        return engine.isSupportedOnThisMac ? engine : .fallback
    }

    /// The stored Whisper model, falling back to the catalog default when the
    /// stored id isn't recognized (settings drift, catalog change, downgrade).
    public static func storedVariant(defaults: UserDefaults = .standard) -> WhisperVariant {
        let stored = defaults.string(forKey: TranscriptionSettingsKeys.whisperModel) ?? ""
        return WhisperVariant.byID(stored)
            ?? WhisperVariant.byID(WhisperVariant.defaultID)
            ?? .small
    }

    // MARK: - Resolution

    /// Resolves the active configuration for one dictation.
    ///
    /// Translation is automatic when English is selected with a multilingual
    /// Whisper model. In that configuration English is the output language;
    /// Whisper detects the spoken source language at decode time.
    public static func resolve(
        selectedLanguage: String,
        defaults: UserDefaults = .standard
    ) async -> Resolution {
        let engine = storedEngine(defaults: defaults)
        let variant: WhisperVariant? = engine == .whisperKit ? storedVariant(defaults: defaults) : nil
        let availability = await TranscriptionLanguagePolicy.availability(engine: engine, variant: variant)
        let language = TranscriptionLanguagePolicy.effectiveLanguage(
            selected: selectedLanguage,
            availability: availability
        )
        return Resolution(
            engine: engine,
            whisperVariant: variant,
            languageCode: language,
            isSelectedLanguageHonored: TranscriptionLanguagePolicy.isSelectionHonored(
                selected: selectedLanguage,
                availability: availability
            ),
            translateToEnglish: shouldTranslateToEnglish(
                engine: engine,
                variant: variant,
                languageCode: language
            )
        )
    }

    /// The single product rule used by both dictation and the Status badge.
    public static func shouldTranslateToEnglish(
        engine: TranscriptionEngine,
        variant: WhisperVariant?,
        languageCode: String
    ) -> Bool {
        engine == .whisperKit
            && !(variant?.isEnglishOnly ?? true)
            && languageCode == "en"
    }

    /// Builds (but does not prepare) the transcriber for a resolution.
    public static func makeTranscriber(for resolution: Resolution) throws -> any FileTranscriber {
        switch resolution.engine {
        case .whisperKit:
            guard let variant = resolution.whisperVariant else {
                throw EngineError.modelNotDownloaded(variant: WhisperVariant.defaultID)
            }
            return WhisperFileTranscriber(variant: variant)

        case .appleSpeech:
            guard #available(macOS 26, *) else {
                throw EngineError.needsNewerOS(minimum: "26.0")
            }
            return AppleSpeechFileTranscriber(languageCode: resolution.languageCode)
        }
    }

    // MARK: - Readiness

    /// Why dictation can't run right now, or `nil` when it can.
    ///
    /// Checked before recording starts so the user gets a "download a model"
    /// prompt instead of a failure after they've already spoken.
    public static func readinessFailure(for resolution: Resolution) -> EngineError? {
        switch resolution.engine {
        case .whisperKit:
            guard let variant = resolution.whisperVariant else {
                return .modelNotDownloaded(variant: WhisperVariant.defaultID)
            }
            guard WhisperModelManager.isDownloaded(variant: variant.whisperKitVariant) else {
                return .modelNotDownloaded(variant: variant.whisperKitVariant)
            }
            return nil

        case .appleSpeech:
            guard SystemProfile.hasMacOS26 else { return .needsNewerOS(minimum: "26.0") }
            return nil
        }
    }
}
