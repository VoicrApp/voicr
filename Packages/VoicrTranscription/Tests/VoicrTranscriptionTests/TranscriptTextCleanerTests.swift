import Foundation
import Testing
@testable import VoicrTranscription

/// These are the highest-value tests in the package: anything that survives the
/// cleaner gets pasted straight into whatever the user was typing in.
@Suite("TranscriptTextCleaner")
struct TranscriptTextCleanerTests {

    // MARK: - Special tokens

    @Test("Strips Whisper's inline special tokens")
    func stripsSpecialTokens() {
        #expect(TranscriptTextCleaner.stripSpecialTokens(
            "<|startoftranscript|><|en|><|transcribe|> Hello there.<|endoftext|>"
        ) == "Hello there.")
    }

    @Test("Strips timestamp tokens")
    func stripsTimestamps() {
        #expect(TranscriptTextCleaner.stripSpecialTokens(
            "<|0.00|> Send the report<|3.42|>"
        ) == "Send the report")
    }

    @Test("Leaves ordinary text untouched apart from trimming")
    func leavesPlainText() {
        #expect(TranscriptTextCleaner.stripSpecialTokens("  Ship it.  ") == "Ship it.")
    }

    @Test("Does not eat angle brackets that aren't special tokens")
    func keepsRealAngleBrackets() {
        #expect(TranscriptTextCleaner.stripSpecialTokens("a < b and b > c") == "a < b and b > c")
    }

    // MARK: - Non-speech annotations

    @Test("Recognizes hallucinated non-speech annotations", arguments: [
        "[BLANK_AUDIO]",
        "[ Silence ]",
        "[silence]",
        "[Pause]",
        "(applause)",
        "[MUSIC PLAYING]",
        "{noise}",
        "[ ... ]",
    ])
    func detectsAnnotations(text: String) {
        #expect(TranscriptTextCleaner.isNonSpeechAnnotation(text))
    }

    @Test("Keeps segments that have real words alongside an annotation")
    func keepsMixedSegments() {
        #expect(!TranscriptTextCleaner.isNonSpeechAnnotation("[MUSIC] let's begin"))
    }

    @Test("Real speech is never an annotation")
    func realSpeechIsNotAnnotation() {
        #expect(!TranscriptTextCleaner.isNonSpeechAnnotation("Call me at 5."))
    }

    // MARK: - Combine

    @Test("Joins segments, single-spaced and trimmed")
    func combinesSegments() {
        let combined = TranscriptTextCleaner.combine(segmentTexts: [
            "<|startoftranscript|> Hello.",
            "  How are you? ",
        ])
        #expect(combined == "Hello. How are you?")
    }

    @Test("Drops annotation-only and empty segments")
    func dropsNoise() {
        let combined = TranscriptTextCleaner.combine(segmentTexts: [
            "[BLANK_AUDIO]",
            "Ship the build.",
            "   ",
            "(applause)",
        ])
        #expect(combined == "Ship the build.")
    }

    @Test("An all-silence transcription combines to empty, not to a placeholder")
    func allSilenceIsEmpty() {
        #expect(TranscriptTextCleaner.combine(
            segmentTexts: ["[BLANK_AUDIO]", "[ Silence ]"]
        ).isEmpty)
    }
}
