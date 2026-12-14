import Foundation
import Testing
import WhisperKit
@testable import VoicrTranscription

/// The user-selectable Auto mode was removed in 3.0, which makes these assertions
/// load-bearing for normal transcription:
/// MeetingMemo's adapter documents that leaving `detectLanguage` unset is *not*
/// "auto" — WhisperKit resolves it to `!usePrefillPrompt`, so an unset value plus
/// a nil language silently transcribes everything as English. Normal transcription
/// therefore passes an explicit language with detection off; automatic English
/// translation is the deliberate source-detection exception.
@Suite("WhisperFileTranscriber.decodingOptions")
struct WhisperDecodingOptionsTests {

    @Test("English-only variants lock to English with detection off")
    func englishOnly() {
        let options = WhisperFileTranscriber.decodingOptions(
            variant: .smallEn, language: "de", translateToEnglish: false
        )
        #expect(options.language == "en")
        #expect(options.detectLanguage == false)
        #expect(options.task == .transcribe)
    }

    @Test("English-only variants never use the translate task")
    func englishOnlyNeverTranslates() {
        let options = WhisperFileTranscriber.decodingOptions(
            variant: .mediumEn, language: nil, translateToEnglish: true
        )
        #expect(options.task == .transcribe)
        #expect(options.language == "en")
    }

    @Test("Multilingual variants use the selected language, detection off")
    func multilingualUsesSelection() {
        let options = WhisperFileTranscriber.decodingOptions(
            variant: .small, language: "uk", translateToEnglish: false
        )
        #expect(options.language == "uk")
        #expect(options.detectLanguage == false)
        #expect(options.task == .transcribe)
    }

    @Test("A nil language degrades to English, not to detection")
    func nilLanguageDegradesToEnglish() {
        let options = WhisperFileTranscriber.decodingOptions(
            variant: .small, language: nil, translateToEnglish: false
        )
        #expect(options.language == "en")
        #expect(options.detectLanguage == false)
    }

    @Test("An unsupported language code degrades to English")
    func unsupportedLanguageDegrades() {
        let options = WhisperFileTranscriber.decodingOptions(
            variant: .largeV3Turbo, language: "zzz", translateToEnglish: false
        )
        #expect(options.language == "en")
    }

    @Test("Translation detects the spoken source language and uses Whisper's translate task")
    func translation() {
        let options = WhisperFileTranscriber.decodingOptions(
            variant: .small, language: "en", translateToEnglish: true
        )
        #expect(options.task == .translate)
        #expect(options.language == nil)
        #expect(options.detectLanguage == true)
    }

    @Test("Timestamps are always suppressed — the text goes straight into a document")
    func noTimestamps() {
        for variant in WhisperVariant.all {
            let options = WhisperFileTranscriber.decodingOptions(
                variant: variant, language: "en", translateToEnglish: false
            )
            #expect(options.withoutTimestamps)
        }
    }
}

@Suite("WhisperLanguage")
struct WhisperLanguageTests {

    @Test("Recognizes real Whisper language codes")
    func supportsKnownCodes() {
        #expect(WhisperLanguage.isSupported("en"))
        #expect(WhisperLanguage.isSupported("de"))
        #expect(WhisperLanguage.isSupported("ja"))
    }

    @Test("Rejects nonsense and the removed auto sentinel")
    func rejectsUnknownCodes() {
        #expect(!WhisperLanguage.isSupported("zzz"))
        #expect(!WhisperLanguage.isSupported(""))
        #expect(!WhisperLanguage.isSupported("auto"))
    }

    @Test("The default code is supported")
    func defaultIsSupported() {
        #expect(WhisperLanguage.isSupported(WhisperLanguage.defaultCode))
    }
}
