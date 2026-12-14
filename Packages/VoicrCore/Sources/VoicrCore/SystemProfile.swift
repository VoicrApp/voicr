import Foundation

/// Hardware and locale facts the engine layers gate on: which Whisper model to
/// default to, whether a model is allowed to appear in the picker at all, and
/// whether the on-device LLM path is even offered.
public enum SystemProfile {
    /// 16 GB+ — the threshold for `whisper-large-v3-turbo` and the 16 GB branch
    /// of the hardware-aware default. A little slack below 16 GiB covers Macs
    /// that report slightly under the round number.
    public static var hasHighRAM: Bool {
        physicalMemoryBytes >= 15_000_000_000
    }

    public static var physicalMemoryBytes: UInt64 {
        ProcessInfo.processInfo.physicalMemory
    }

    /// Installed physical RAM in GB (decimal). A 16 GB Mac reports ~17.2 here,
    /// so comparing against a labelled minimum (e.g. 16) leaves the usual
    /// GiB-vs-GB slack without an explicit fudge factor.
    public static var physicalRAMGB: Double {
        Double(physicalMemoryBytes) / 1_000_000_000
    }

    public static var isEnglishLocale: Bool {
        Locale.current.language.languageCode?.identifier == "en"
    }

    /// Human-readable name of the current locale, e.g. "English (United States)".
    ///
    /// Composed from the language and region rather than localizing the raw
    /// identifier: a Mac with a region override has an identifier like
    /// `en_US@rg=dezzzz`, which `localizedString(forIdentifier:)` hands back
    /// unchanged — and that string then shows up verbatim in the UI.
    public static var localeDisplayName: String {
        let locale = Locale.current
        guard let languageCode = locale.language.languageCode?.identifier,
              let language = locale.localizedString(forLanguageCode: languageCode)
        else {
            return locale.identifier
        }
        guard let regionCode = locale.region?.identifier,
              let region = locale.localizedString(forRegionCode: regionCode)
        else {
            return language
        }
        return "\(language) (\(region))"
    }

    /// Whether this Mac runs macOS 26 or newer — the floor for Apple's
    /// `SpeechAnalyzer` transcription and for Apple Intelligence.
    public static var hasMacOS26: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }
}
