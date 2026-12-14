import Foundation
import Testing
import VoicrCore
@testable import VoicrTranscription

@Suite("TranscriptionEngineRouter")
struct TranscriptionEngineRouterTests {

    /// An isolated defaults domain so tests never touch the real app's settings.
    private func makeDefaults() -> UserDefaults {
        let suite = "voicr.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    // MARK: - Stored engine

    @Test("With nothing stored, WhisperKit is the fallback — it runs on every supported Mac")
    func engineFallback() {
        #expect(TranscriptionEngineRouter.storedEngine(defaults: makeDefaults()) == .whisperKit)
    }

    @Test("A stored engine is honored when this Mac can run it")
    func honorsStoredEngine() {
        let defaults = makeDefaults()
        defaults.set(TranscriptionEngine.whisperKit.rawValue, forKey: TranscriptionSettingsKeys.engine)
        #expect(TranscriptionEngineRouter.storedEngine(defaults: defaults) == .whisperKit)
    }

    @Test("Garbage in the engine key falls back instead of trapping")
    func garbageEngineFallsBack() {
        let defaults = makeDefaults()
        defaults.set("transcribe-o-matic", forKey: TranscriptionSettingsKeys.engine)
        #expect(TranscriptionEngineRouter.storedEngine(defaults: defaults) == .whisperKit)
    }

    @Test("Apple Speech is only honored on macOS 26")
    func appleSpeechGatedByOS() {
        let defaults = makeDefaults()
        defaults.set(TranscriptionEngine.appleSpeech.rawValue, forKey: TranscriptionSettingsKeys.engine)
        let resolved = TranscriptionEngineRouter.storedEngine(defaults: defaults)
        if SystemProfile.hasMacOS26 {
            #expect(resolved == .appleSpeech)
        } else {
            #expect(resolved == .whisperKit)
        }
    }

    // MARK: - Stored variant

    @Test("With nothing stored, the catalog default is used")
    func variantFallback() {
        let variant = TranscriptionEngineRouter.storedVariant(defaults: makeDefaults())
        #expect(variant.id == WhisperVariant.defaultID)
    }

    @Test("An unrecognized stored model id falls back to the catalog default")
    func staleVariantFallsBack() {
        let defaults = makeDefaults()
        // A model that existed in MeetingMemo's catalog but not Voicr's.
        defaults.set("whisper-base.en", forKey: TranscriptionSettingsKeys.whisperModel)
        #expect(TranscriptionEngineRouter.storedVariant(defaults: defaults).id == WhisperVariant.defaultID)
    }

    @Test("A recognized stored model id is honored")
    func honorsStoredVariant() {
        let defaults = makeDefaults()
        defaults.set(WhisperVariant.mediumEn.id, forKey: TranscriptionSettingsKeys.whisperModel)
        #expect(TranscriptionEngineRouter.storedVariant(defaults: defaults) == .mediumEn)
    }

    // MARK: - Resolution

    @Test("Resolving a multilingual model honors the app's selected language")
    func resolvesMultilingualLanguage() async {
        let defaults = makeDefaults()
        defaults.set(TranscriptionEngine.whisperKit.rawValue, forKey: TranscriptionSettingsKeys.engine)
        defaults.set(WhisperVariant.small.id, forKey: TranscriptionSettingsKeys.whisperModel)

        let resolution = await TranscriptionEngineRouter.resolve(
            selectedLanguage: "de", defaults: defaults
        )
        #expect(resolution.engine == .whisperKit)
        #expect(resolution.whisperVariant == .small)
        #expect(resolution.languageCode == "de")
        #expect(resolution.isSelectedLanguageHonored)
    }

    @Test("Resolving an English-only model clamps the language and flags the override")
    func clampsEnglishOnly() async {
        let defaults = makeDefaults()
        defaults.set(TranscriptionEngine.whisperKit.rawValue, forKey: TranscriptionSettingsKeys.engine)
        defaults.set(WhisperVariant.smallEn.id, forKey: TranscriptionSettingsKeys.whisperModel)

        let resolution = await TranscriptionEngineRouter.resolve(
            selectedLanguage: "de", defaults: defaults
        )
        #expect(resolution.languageCode == "en")
        #expect(!resolution.isSelectedLanguageHonored)
    }

    @Test("A legacy 'auto' selection never reaches the engine")
    func legacyAutoIsResolved() async {
        let defaults = makeDefaults()
        defaults.set(TranscriptionEngine.whisperKit.rawValue, forKey: TranscriptionSettingsKeys.engine)
        defaults.set(WhisperVariant.small.id, forKey: TranscriptionSettingsKeys.whisperModel)

        let resolution = await TranscriptionEngineRouter.resolve(
            selectedLanguage: "auto", defaults: defaults
        )
        #expect(resolution.languageCode != "auto")
        #expect(WhisperLanguage.isSupported(resolution.languageCode))
    }

    @Test("English automatically enables translation for multilingual Whisper")
    func englishEnablesTranslationForMultilingualWhisper() async {
        let defaults = makeDefaults()
        defaults.set(TranscriptionEngine.whisperKit.rawValue, forKey: TranscriptionSettingsKeys.engine)
        defaults.set(WhisperVariant.small.id, forKey: TranscriptionSettingsKeys.whisperModel)

        let whisper = await TranscriptionEngineRouter.resolve(
            selectedLanguage: "en", defaults: defaults
        )
        #expect(whisper.translateToEnglish)
    }

    @Test("A non-English language keeps multilingual Whisper in transcription mode")
    func nonEnglishDoesNotTranslate() async {
        let defaults = makeDefaults()
        defaults.set(TranscriptionEngine.whisperKit.rawValue, forKey: TranscriptionSettingsKeys.engine)
        defaults.set(WhisperVariant.small.id, forKey: TranscriptionSettingsKeys.whisperModel)

        let resolution = await TranscriptionEngineRouter.resolve(
            selectedLanguage: "de", defaults: defaults
        )
        #expect(!resolution.translateToEnglish)
    }

    @Test("English-only models never translate")
    func englishOnlyDoesNotTranslate() async {
        let defaults = makeDefaults()
        defaults.set(TranscriptionEngine.whisperKit.rawValue, forKey: TranscriptionSettingsKeys.engine)
        defaults.set(WhisperVariant.smallEn.id, forKey: TranscriptionSettingsKeys.whisperModel)

        let resolution = await TranscriptionEngineRouter.resolve(
            selectedLanguage: "en", defaults: defaults
        )
        #expect(!resolution.translateToEnglish)
    }

    @Test("The shared translation rule requires multilingual Whisper and English")
    func automaticTranslationRuleMatrix() {
        #expect(TranscriptionEngineRouter.shouldTranslateToEnglish(
            engine: .whisperKit, variant: .small, languageCode: "en"
        ))
        #expect(!TranscriptionEngineRouter.shouldTranslateToEnglish(
            engine: .whisperKit, variant: .small, languageCode: "de"
        ))
        #expect(!TranscriptionEngineRouter.shouldTranslateToEnglish(
            engine: .whisperKit, variant: .smallEn, languageCode: "en"
        ))
        #expect(!TranscriptionEngineRouter.shouldTranslateToEnglish(
            engine: .appleSpeech, variant: nil, languageCode: "en"
        ))
    }

    // MARK: - Cache identity

    @Test("Cache keys separate models, and ignore language for Whisper")
    func whisperCacheKeyIgnoresLanguage() {
        let a = TranscriptionEngineRouter.Resolution(
            engine: .whisperKit, whisperVariant: .small, languageCode: "de",
            isSelectedLanguageHonored: true, translateToEnglish: false
        )
        let b = TranscriptionEngineRouter.Resolution(
            engine: .whisperKit, whisperVariant: .small, languageCode: "fr",
            isSelectedLanguageHonored: true, translateToEnglish: false
        )
        let c = TranscriptionEngineRouter.Resolution(
            engine: .whisperKit, whisperVariant: .mediumEn, languageCode: "en",
            isSelectedLanguageHonored: true, translateToEnglish: false
        )
        // Language is a decode-time option, so the loaded model is reusable.
        #expect(a.cacheKey == b.cacheKey)
        #expect(a.cacheKey != c.cacheKey)
    }

    @Test("Apple Speech cache keys include the language — its transcriber is locale-bound")
    func appleCacheKeyIncludesLanguage() {
        let de = TranscriptionEngineRouter.Resolution(
            engine: .appleSpeech, whisperVariant: nil, languageCode: "de",
            isSelectedLanguageHonored: true, translateToEnglish: false
        )
        let fr = TranscriptionEngineRouter.Resolution(
            engine: .appleSpeech, whisperVariant: nil, languageCode: "fr",
            isSelectedLanguageHonored: true, translateToEnglish: false
        )
        #expect(de.cacheKey != fr.cacheKey)
    }

    // MARK: - Readiness

    @Test("A model that isn't on disk blocks dictation before recording starts")
    func readinessRequiresDownloadedModel() {
        let resolution = TranscriptionEngineRouter.Resolution(
            engine: .whisperKit, whisperVariant: .largeV3Turbo, languageCode: "en",
            isSelectedLanguageHonored: true, translateToEnglish: false
        )
        // Nothing is downloaded in a test environment.
        if !WhisperModelManager.isDownloaded(variant: WhisperVariant.largeV3Turbo.whisperKitVariant) {
            #expect(TranscriptionEngineRouter.readinessFailure(for: resolution)
                == .modelNotDownloaded(variant: "openai_whisper-large-v3_turbo"))
        }
    }

    @Test("Apple Speech readiness depends only on the OS")
    func appleReadiness() {
        let resolution = TranscriptionEngineRouter.Resolution(
            engine: .appleSpeech, whisperVariant: nil, languageCode: "en",
            isSelectedLanguageHonored: true, translateToEnglish: false
        )
        let failure = TranscriptionEngineRouter.readinessFailure(for: resolution)
        #expect(failure == (SystemProfile.hasMacOS26 ? nil : .needsNewerOS(minimum: "26.0")))
    }
}
