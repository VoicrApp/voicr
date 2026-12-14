import Foundation

/// The outcome of one dictation: what was heard, and what gets pasted.
///
/// Replaces 2.x's `ProcessResult` (which also carried server usage counters —
/// there is no metering in 3.0). Both fields are kept: `content` is what the
/// user gets and what History stores, while `transcription` preserves the raw
/// words so a failed or refused polish can fall back to them.
struct DictationResult {
    /// What actually gets pasted or saved — polished when an AI engine is
    /// configured and polishing applies, otherwise identical to `transcription`.
    let content: String

    /// The raw transcript straight from the transcription engine, before any
    /// rewriting.
    let transcription: String

    /// Whether an AI engine rewrote the transcript. `false` means `content` is
    /// the raw transcript — either because no AI engine is configured, because
    /// polishing was skipped for this context, or because the rewrite failed and
    /// we fell back rather than losing the user's words.
    let wasPolished: Bool

    init(content: String, transcription: String, wasPolished: Bool) {
        self.content = content
        self.transcription = transcription
        self.wasPolished = wasPolished
    }

    /// A result that was never polished — `content` is the transcript itself.
    static func raw(_ transcription: String) -> DictationResult {
        DictationResult(content: transcription, transcription: transcription, wasPolished: false)
    }
}
