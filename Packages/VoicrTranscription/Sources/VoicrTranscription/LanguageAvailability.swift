import Foundation

/// Which languages the currently selected engine + model will actually accept.
///
/// The three pairings differ, and the picker must never offer a language the
/// engine would ignore:
///
/// | Engine / model                     | Codes                        | UI |
/// |------------------------------------|------------------------------|----|
/// | Whisper `small.en` / `medium.en`   | `["en"]`                     | no dropdown — a static "English" row |
/// | Apple Speech (macOS 26)            | ~10 from `supportedLocales`  | short dropdown |
/// | Whisper `small` / `large-v3-turbo` | ~100 from WhisperKit         | full dropdown |
///
/// There is no Auto choice: a language is always explicitly selected. Normal
/// transcription uses that language; automatic English translation detects its
/// spoken source language internally because English is the output choice.
public struct LanguageAvailability: Sendable, Equatable {
    /// ISO-639-1 codes the engine accepts. Never empty.
    public let codes: Set<String>

    public init(codes: Set<String>) {
        self.codes = codes.isEmpty ? ["en"] : codes
    }

    /// A dropdown is only worth showing when there's a choice to make.
    public var isPickerVisible: Bool { codes.count > 1 }

    /// The only possible language, when there is only one.
    public var onlyCode: String? { codes.count == 1 ? codes.first : nil }

    public func allows(_ code: String) -> Bool { codes.contains(code) }
}

/// Resolves an engine + model pairing to its language availability, and clamps
/// the user's stored selection onto it.
///
/// Both the picker UI and the transcription path resolve through here, so the
/// language displayed and the language actually decoded can't drift apart — a
/// user who had German selected and then switches to `whisper-small.en` sees
/// "English" *and* gets English, instead of seeing German and getting English.
public enum TranscriptionLanguagePolicy {
    /// Whether choosing a language is meaningful for this engine/model.
    ///
    /// This deliberately does not depend on the asynchronously loaded locale
    /// count. Apple Speech is a multi-language engine even while its supported
    /// locales are still being queried; only English-only Whisper variants have
    /// no choice to present.
    public static func shouldShowPicker(
        engine: TranscriptionEngine,
        variant: WhisperVariant?
    ) -> Bool {
        switch engine {
        case .appleSpeech:
            true
        case .whisperKit:
            !(variant?.isEnglishOnly ?? true)
        }
    }

    public static func availability(
        engine: TranscriptionEngine,
        variant: WhisperVariant?
    ) async -> LanguageAvailability {
        switch engine {
        case .appleSpeech:
            // Framework query, cached after the first call. An empty answer
            // (below macOS 26, or nothing installed) degrades to English rather
            // than an empty picker.
            let codes = await AppleSpeechEngine.supportedLanguageCodes()
            return LanguageAvailability(codes: codes)

        case .whisperKit:
            guard let variant, !variant.isEnglishOnly else {
                return LanguageAvailability(codes: ["en"])
            }
            return LanguageAvailability(codes: WhisperLanguage.supportedCodes)
        }
    }

    /// The language actually handed to the engine, given the stored selection.
    /// Falls back to the Mac's own language, then English, then any supported
    /// code — so this never returns something the engine would reject.
    public static func effectiveLanguage(
        selected: String,
        availability: LanguageAvailability
    ) -> String {
        if availability.allows(selected) { return selected }
        if let system = Locale.current.language.languageCode?.identifier,
           availability.allows(system) { return system }
        if availability.allows("en") { return "en" }
        return availability.codes.sorted().first ?? "en"
    }

    /// Whether the stored selection survived the clamp. The UI shows a short
    /// notice when it didn't, so the override is never invisible.
    public static func isSelectionHonored(
        selected: String,
        availability: LanguageAvailability
    ) -> Bool {
        availability.allows(selected)
    }
}
