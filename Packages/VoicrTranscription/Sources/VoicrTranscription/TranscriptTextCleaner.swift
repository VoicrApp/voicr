import Foundation

/// Pure string hygiene applied to raw Whisper output before it reaches the
/// user's document. Kept free of WhisperKit types so it is unit-testable on its
/// own — these are the highest-value tests in the package, because every one of
/// these artifacts would otherwise be pasted into whatever the user was typing in.
///
/// Ported from the statics on MeetingMemo's `WhisperKitAdapter`.
public enum TranscriptTextCleaner {
    /// Whisper emits `<|startoftranscript|>`, `<|en|>`, `<|transcribe|>`,
    /// `<|endoftext|>`, and `<|1.23|>` timestamp tokens inline in segment text.
    /// None of them are meant for end users.
    public static func stripSpecialTokens(_ raw: String) -> String {
        let stripped = raw.replacingOccurrences(
            of: #"<\|[^|]*\|>"#,
            with: "",
            options: .regularExpression
        )
        return stripped.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whisper hallucinates bracketed non-speech annotations — `[BLANK_AUDIO]`,
    /// `[ Silence ]`, `[silence]`, `[Pause]`, `(applause)`, `[MUSIC PLAYING]` —
    /// when a chunk is silent or near-silent. A segment counts as a non-speech
    /// annotation when removing every bracketed / parenthesized / braced group
    /// leaves no letters or digits behind. Segments with real words alongside an
    /// annotation are kept.
    public static func isNonSpeechAnnotation(_ text: String) -> Bool {
        let withoutBrackets = text.replacingOccurrences(
            of: #"[\[\(\{][^\[\]\(\)\{\}]*[\]\)\}]"#,
            with: "",
            options: .regularExpression
        )
        return !withoutBrackets.contains { $0.isLetter || $0.isNumber }
    }

    /// Joins the per-segment texts of one transcription into a single string:
    /// special tokens stripped, non-speech annotations dropped, single-spaced,
    /// trimmed.
    public static func combine(segmentTexts: [String]) -> String {
        var pieces: [String] = []
        for text in segmentTexts {
            let cleaned = stripSpecialTokens(text)
            if cleaned.isEmpty { continue }
            if isNonSpeechAnnotation(cleaned) { continue }
            pieces.append(cleaned)
        }
        return pieces
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
