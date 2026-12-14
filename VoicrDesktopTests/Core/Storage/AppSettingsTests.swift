import XCTest
import SwiftData
@testable import Voicr_Desktop

final class AppSettingsTests: XCTestCase {

    // MARK: - Default Values

    func testDefaultValues() {
        let settings = AppSettings()

        XCTAssertEqual(settings.defaultPrompt, "Rewrite this clearly and professionally")
        XCTAssertEqual(settings.activationKey, "fn")
        XCTAssertEqual(settings.maxRecordingDuration, 180)
        XCTAssertTrue(settings.audioFeedback)
        XCTAssertFalse(settings.launchAtLogin)
        XCTAssertEqual(settings.resultsWindowPosition, .center)
        XCTAssertEqual(settings.theme, .system)
        XCTAssertFalse(settings.onboardingCompleted)
        XCTAssertTrue(settings.skipPolishingForDefault)
        XCTAssertTrue(settings.autoCopyToClipboard)
        XCTAssertTrue(settings.muteAudioWhileRecording)
        XCTAssertTrue(settings.recentLanguages.isEmpty)
    }

    func testDefaultPromptAcceptsExactlyMaximumLength() {
        let prompt = String(repeating: "a", count: DefaultPromptValidation.maxLength)

        let settings = AppSettings(defaultPrompt: prompt)

        XCTAssertEqual(settings.defaultPrompt, prompt)
        XCTAssertEqual(settings.defaultPrompt.count, 500)
    }

    func testDefaultPromptClampsInitialValueToMaximumLength() {
        let prompt = String(repeating: "a", count: DefaultPromptValidation.maxLength + 1)

        let settings = AppSettings(defaultPrompt: prompt)

        XCTAssertEqual(settings.defaultPrompt, String(repeating: "a", count: 500))
        XCTAssertEqual(settings.defaultPrompt.count, 500)
    }

    func testDefaultPromptUpdateClampsWithoutSplittingComposedCharacters() {
        let character = "👨‍👩‍👧‍👦"
        let settings = AppSettings(defaultPrompt: "Old prompt")

        settings.updateDefaultPrompt(
            String(repeating: character, count: DefaultPromptValidation.maxLength + 1)
        )

        XCTAssertEqual(settings.defaultPrompt.count, 500)
        XCTAssertEqual(settings.defaultPrompt.last, Character(character))
    }

    // MARK: - Language Detection

    func testDetectSystemLanguageReturnsSupported() {
        let detected = AppSettings.detectSystemLanguage()
        XCTAssertTrue(SupportedLanguage.allCodes.contains(detected))
    }

    // MARK: - Window Position

    func testWindowPositionRawValueMapping() {
        let settings = AppSettings()

        settings.resultsWindowPosition = .topRight
        XCTAssertEqual(settings.resultsWindowPositionRaw, "topRight")
        XCTAssertEqual(settings.resultsWindowPosition, .topRight)

        settings.resultsWindowPosition = .nearCursor
        XCTAssertEqual(settings.resultsWindowPositionRaw, "nearCursor")

        settings.resultsWindowPosition = .bottomRight
        XCTAssertEqual(settings.resultsWindowPositionRaw, "bottomRight")

        settings.resultsWindowPosition = .center
        XCTAssertEqual(settings.resultsWindowPositionRaw, "center")
    }

    func testWindowPositionInvalidRawValue() {
        let settings = AppSettings()
        settings.resultsWindowPositionRaw = "invalid"
        XCTAssertEqual(settings.resultsWindowPosition, .center, "Should fall back to .center")
    }

    // MARK: - Theme

    func testThemeRawValueMapping() {
        let settings = AppSettings()

        settings.theme = .light
        XCTAssertEqual(settings.themeRaw, "light")
        XCTAssertEqual(settings.theme, .light)

        settings.theme = .dark
        XCTAssertEqual(settings.themeRaw, "dark")

        settings.theme = .system
        XCTAssertEqual(settings.themeRaw, "system")
    }

    func testThemeInvalidRawValue() {
        let settings = AppSettings()
        settings.themeRaw = "invalid"
        XCTAssertEqual(settings.theme, .system, "Should fall back to .system")
    }

    func testThemeDisplayNames() {
        XCTAssertEqual(AppTheme.system.displayName, "System")
        XCTAssertEqual(AppTheme.light.displayName, "Light")
        XCTAssertEqual(AppTheme.dark.displayName, "Dark")
    }

    // MARK: - Recent Languages

    func testAddRecentLanguage() {
        let settings = AppSettings()

        settings.addRecentLanguage("fr")
        XCTAssertEqual(settings.recentLanguages, ["fr"])

        settings.addRecentLanguage("de")
        XCTAssertEqual(settings.recentLanguages, ["de", "fr"])
    }

    func testAddRecentLanguageMoveToFront() {
        let settings = AppSettings()

        settings.addRecentLanguage("fr")
        settings.addRecentLanguage("de")
        settings.addRecentLanguage("fr") // re-add

        XCTAssertEqual(settings.recentLanguages, ["fr", "de"])
    }

    func testAddRecentLanguageMaxFive() {
        let settings = AppSettings()

        for lang in ["a", "b", "c", "d", "e", "f"] {
            settings.addRecentLanguage(lang)
        }

        XCTAssertEqual(settings.recentLanguages.count, 5)
        XCTAssertEqual(settings.recentLanguages.first, "f")
        XCTAssertFalse(settings.recentLanguages.contains("a"))
    }

    func testUpdateLanguage() {
        let settings = AppSettings()

        settings.updateLanguage("ja")
        XCTAssertEqual(settings.language, "ja")
        XCTAssertEqual(settings.recentLanguages.first, "ja")
    }

    // MARK: - Custom Init

    func testCustomInit() {
        let settings = AppSettings(
            language: "fr",
            defaultPrompt: "Custom prompt",
            activationKey: "optionR",
            maxRecordingDuration: 60,
            audioFeedback: false,
            launchAtLogin: true,
            resultsWindowPosition: .topRight,
            theme: .dark,
            onboardingCompleted: true,
            skipPolishingForDefault: false,
            autoCopyToClipboard: false,
            muteAudioWhileRecording: false
        )

        XCTAssertEqual(settings.language, "fr")
        XCTAssertEqual(settings.defaultPrompt, "Custom prompt")
        XCTAssertEqual(settings.activationKey, "optionR")
        XCTAssertEqual(settings.maxRecordingDuration, 60)
        XCTAssertFalse(settings.audioFeedback)
        XCTAssertTrue(settings.launchAtLogin)
        XCTAssertEqual(settings.resultsWindowPosition, .topRight)
        XCTAssertEqual(settings.theme, .dark)
        XCTAssertTrue(settings.onboardingCompleted)
        XCTAssertFalse(settings.skipPolishingForDefault)
        XCTAssertFalse(settings.autoCopyToClipboard)
        XCTAssertFalse(settings.muteAudioWhileRecording)
    }

    // MARK: - Persistence

    func testPersistence() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        let settings = AppSettings(language: "es", defaultPrompt: "Custom")
        context.insert(settings)
        try context.save()

        let descriptor = FetchDescriptor<AppSettings>()
        let fetched = try context.fetch(descriptor)

        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.language, "es")
        XCTAssertEqual(fetched.first?.defaultPrompt, "Custom")
    }

    // MARK: - Default Corrections

    @MainActor
    func testFreshProfileGetsThreeDefaultCorrections() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext
        let defaults = isolatedDefaults()

        XCTAssertTrue(DefaultCorrections.seedIfNeeded(in: context, defaults: defaults))

        let corrections = try context.fetch(
            FetchDescriptor<Correction>(sortBy: [SortDescriptor(\.name)])
        )
        XCTAssertEqual(corrections.count, 3)
        XCTAssertEqual(corrections.map(\.name), ["Fix grammar", "Make it casual", "Make it polite"])
        XCTAssertTrue(corrections.allSatisfy(\.isEnabled))
        XCTAssertTrue(defaults.bool(forKey: DefaultCorrections.seededDefaultsKey))
    }

    @MainActor
    func testDefaultCorrectionPromptsPreserveMeaningAndLanguage() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext
        DefaultCorrections.seedIfNeeded(in: context, defaults: isolatedDefaults())

        let corrections = try context.fetch(FetchDescriptor<Correction>())
        XCTAssertEqual(Set(corrections.map(\.prompt)), Set(DefaultCorrections.definitions.map(\.prompt)))
        XCTAssertTrue(corrections.allSatisfy { $0.prompt.contains("original meaning") })
        XCTAssertTrue(corrections.allSatisfy { $0.prompt.contains("language") })
    }

    @MainActor
    func testDefaultCorrectionsAreNeverDuplicated() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext
        let defaults = isolatedDefaults()

        XCTAssertTrue(DefaultCorrections.seedIfNeeded(in: context, defaults: defaults))
        XCTAssertFalse(DefaultCorrections.seedIfNeeded(in: context, defaults: defaults))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Correction>()), 3)
    }

    @MainActor
    func testExistingCorrectionPreventsDefaultsFromBeingAdded() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext
        let defaults = isolatedDefaults()
        context.insert(Correction(name: "My correction", prompt: "My prompt"))
        try context.save()

        XCTAssertFalse(DefaultCorrections.seedIfNeeded(in: context, defaults: defaults))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Correction>()), 1)
        XCTAssertTrue(defaults.bool(forKey: DefaultCorrections.seededDefaultsKey))
    }

    @MainActor
    func testDeletingAllDefaultsDoesNotRecreateThem() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext
        let defaults = isolatedDefaults()
        DefaultCorrections.seedIfNeeded(in: context, defaults: defaults)

        for correction in try context.fetch(FetchDescriptor<Correction>()) {
            context.delete(correction)
        }
        try context.save()

        XCTAssertFalse(DefaultCorrections.seedIfNeeded(in: context, defaults: defaults))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Correction>()), 0)
    }

    private func isolatedDefaults() -> UserDefaults {
        let suiteName = "voicr.tests.default-corrections.\(UUID().uuidString)"
        return UserDefaults(suiteName: suiteName)!
    }

    // MARK: - WindowPosition Enum

    func testWindowPositionAllCases() {
        let cases = WindowPosition.allCases
        XCTAssertEqual(cases.count, 4)
        XCTAssertTrue(cases.contains(.center))
        XCTAssertTrue(cases.contains(.nearCursor))
        XCTAssertTrue(cases.contains(.topRight))
        XCTAssertTrue(cases.contains(.bottomRight))
    }

    // MARK: - AppTheme Enum

    func testAppThemeAllCases() {
        let cases = AppTheme.allCases
        XCTAssertEqual(cases.count, 3)
        XCTAssertTrue(cases.contains(.system))
        XCTAssertTrue(cases.contains(.light))
        XCTAssertTrue(cases.contains(.dark))
    }
}
