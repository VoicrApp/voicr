import Foundation
import WhisperKit

/// Validation for the language code Voicr passes into WhisperKit.
///
/// Voicr already owns a 100-language picker in the app target
/// (`SupportedLanguage`), so this deliberately does **not** duplicate that list.
/// It only answers "would WhisperKit accept this code?", using WhisperKit's own
/// `Constants.languages` map as the source of truth, so a stale or hand-typed
/// code can never reach the decoder as an invalid prefill token.
public enum WhisperLanguage {
    /// Used when nothing else is known.
    public static let defaultCode = "en"

    /// Every language code WhisperKit's multilingual models accept.
    public static let supportedCodes: Set<String> = Set(Constants.languages.values)

    public static func isSupported(_ code: String) -> Bool {
        supportedCodes.contains(code)
    }
}
