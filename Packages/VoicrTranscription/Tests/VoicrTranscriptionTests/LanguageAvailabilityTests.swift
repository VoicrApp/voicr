import Foundation
import Testing
@testable import VoicrTranscription

@Suite("LanguageAvailability")
struct LanguageAvailabilityTests {

    @Test("A single-language engine hides the picker")
    func singleLanguageHidesPicker() {
        let availability = LanguageAvailability(codes: ["en"])
        #expect(!availability.isPickerVisible)
        #expect(availability.onlyCode == "en")
    }

    @Test("A multi-language engine shows the picker")
    func multiLanguageShowsPicker() {
        let availability = LanguageAvailability(codes: ["en", "de", "fr"])
        #expect(availability.isPickerVisible)
        #expect(availability.onlyCode == nil)
    }

    @Test("Picker visibility follows engine capability while locales load")
    func pickerVisibilityFollowsEngineCapability() {
        #expect(TranscriptionLanguagePolicy.shouldShowPicker(
            engine: .appleSpeech, variant: nil
        ))
        #expect(TranscriptionLanguagePolicy.shouldShowPicker(
            engine: .whisperKit, variant: .small
        ))
        #expect(!TranscriptionLanguagePolicy.shouldShowPicker(
            engine: .whisperKit, variant: .smallEn
        ))
        #expect(!TranscriptionLanguagePolicy.shouldShowPicker(
            engine: .whisperKit, variant: nil
        ))
    }

    @Test("An empty code set degrades to English rather than an empty picker")
    func emptyDegradesToEnglish() {
        let availability = LanguageAvailability(codes: [])
        #expect(availability.codes == ["en"])
        #expect(!availability.isPickerVisible)
    }

    @Test("Whisper English-only variants are locked to English")
    func whisperEnglishOnly() async {
        for variant in [WhisperVariant.smallEn, .mediumEn] {
            let availability = await TranscriptionLanguagePolicy.availability(
                engine: .whisperKit, variant: variant
            )
            #expect(availability.codes == ["en"])
            #expect(!availability.isPickerVisible)
        }
    }

    @Test("Whisper multilingual variants offer the full Whisper language set")
    func whisperMultilingual() async {
        for variant in [WhisperVariant.small, .largeV3Turbo] {
            let availability = await TranscriptionLanguagePolicy.availability(
                engine: .whisperKit, variant: variant
            )
            #expect(availability.isPickerVisible)
            #expect(availability.codes.count > 50)
            #expect(availability.allows("en"))
            #expect(availability.allows("de"))
            #expect(availability.allows("uk"))
        }
    }
}

@Suite("TranscriptionLanguagePolicy.effectiveLanguage")
struct EffectiveLanguageTests {

    @Test("An allowed selection is used as-is")
    func honorsAllowedSelection() {
        let availability = LanguageAvailability(codes: ["en", "de", "fr"])
        #expect(TranscriptionLanguagePolicy.effectiveLanguage(
            selected: "de", availability: availability
        ) == "de")
    }

    @Test("An unsupported selection falls back to English")
    func clampsToEnglish() {
        let availability = LanguageAvailability(codes: ["en", "de"])
        #expect(TranscriptionLanguagePolicy.effectiveLanguage(
            selected: "uk", availability: availability
        ) == "en")
    }

    @Test("An English-only model overrides any other selection")
    func englishOnlyOverrides() {
        let availability = LanguageAvailability(codes: ["en"])
        #expect(TranscriptionLanguagePolicy.effectiveLanguage(
            selected: "ja", availability: availability
        ) == "en")
    }

    @Test("Falls back to some supported code when English isn't available either")
    func fallsBackToAnySupported() {
        let availability = LanguageAvailability(codes: ["de", "fr"])
        let resolved = TranscriptionLanguagePolicy.effectiveLanguage(
            selected: "ja", availability: availability
        )
        #expect(availability.allows(resolved))
    }

    @Test("Legacy 'auto' selections are clamped like any other unsupported code")
    func legacyAutoIsClamped() {
        // 3.0 removed auto-detect, but a 2.x install can still have "auto"
        // stored. It must resolve to a real language, never leak through.
        let availability = LanguageAvailability(codes: ["en", "de"])
        let resolved = TranscriptionLanguagePolicy.effectiveLanguage(
            selected: "auto", availability: availability
        )
        #expect(resolved != "auto")
        #expect(availability.allows(resolved))
    }

    @Test("isSelectionHonored reports whether the UI must explain an override")
    func honoredReporting() {
        let availability = LanguageAvailability(codes: ["en"])
        #expect(TranscriptionLanguagePolicy.isSelectionHonored(
            selected: "en", availability: availability
        ))
        #expect(!TranscriptionLanguagePolicy.isSelectionHonored(
            selected: "de", availability: availability
        ))
    }
}
