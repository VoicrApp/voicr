import XCTest
import SwiftData
@testable import Voicr_Desktop

final class AppSettingsExtendedTests: XCTestCase {

    // MARK: - updateLanguage chaining

    func testUpdateLanguageMultipleTimes() {
        let settings = AppSettings()
        settings.updateLanguage("fr")
        settings.updateLanguage("de")
        settings.updateLanguage("ja")

        XCTAssertEqual(settings.language, "ja")
        XCTAssertEqual(settings.recentLanguages, ["ja", "de", "fr"])
    }

    func testUpdateLanguageSameLanguageTwice() {
        let settings = AppSettings()
        settings.updateLanguage("fr")
        settings.updateLanguage("fr")

        XCTAssertEqual(settings.language, "fr")
        XCTAssertEqual(settings.recentLanguages.count, 1)
    }

    // MARK: - addRecentLanguage edge cases

    func testAddRecentLanguageExactlyFive() {
        let settings = AppSettings()
        for lang in ["a", "b", "c", "d", "e"] {
            settings.addRecentLanguage(lang)
        }
        XCTAssertEqual(settings.recentLanguages.count, 5)
        XCTAssertEqual(settings.recentLanguages, ["e", "d", "c", "b", "a"])
    }

    func testAddRecentLanguageReorderPreservesOthers() {
        let settings = AppSettings()
        for lang in ["a", "b", "c", "d", "e"] {
            settings.addRecentLanguage(lang)
        }
        // Move "a" to front
        settings.addRecentLanguage("a")
        XCTAssertEqual(settings.recentLanguages, ["a", "e", "d", "c", "b"])
    }

    func testAddRecentLanguageEmptyString() {
        let settings = AppSettings()
        settings.addRecentLanguage("")
        XCTAssertEqual(settings.recentLanguages.count, 1)
        XCTAssertEqual(settings.recentLanguages.first, "")
    }

    // MARK: - WindowPosition Codable

    func testWindowPositionCodable() throws {
        for position in WindowPosition.allCases {
            let data = try JSONEncoder().encode(position)
            let decoded = try JSONDecoder().decode(WindowPosition.self, from: data)
            XCTAssertEqual(decoded, position)
        }
    }

    // MARK: - AppTheme Codable

    func testAppThemeCodable() throws {
        for theme in AppTheme.allCases {
            let data = try JSONEncoder().encode(theme)
            let decoded = try JSONDecoder().decode(AppTheme.self, from: data)
            XCTAssertEqual(decoded, theme)
        }
    }

    // MARK: - WindowPosition rawValues

    func testWindowPositionRawValues() {
        XCTAssertEqual(WindowPosition.center.rawValue, "center")
        XCTAssertEqual(WindowPosition.nearCursor.rawValue, "nearCursor")
        XCTAssertEqual(WindowPosition.topRight.rawValue, "topRight")
        XCTAssertEqual(WindowPosition.bottomRight.rawValue, "bottomRight")
    }

    // MARK: - AppTheme rawValues

    func testAppThemeRawValues() {
        XCTAssertEqual(AppTheme.system.rawValue, "system")
        XCTAssertEqual(AppTheme.light.rawValue, "light")
        XCTAssertEqual(AppTheme.dark.rawValue, "dark")
    }

    // MARK: - Persistence with all fields

    func testPersistencePreservesAllFields() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        let settings = AppSettings(
            language: "ja",
            recentLanguages: ["ja", "en", "fr"],
            defaultPrompt: "Custom",
            activationKey: "optionR",
            maxRecordingDuration: 60,
            audioFeedback: false,
            launchAtLogin: true,
            resultsWindowPosition: .bottomRight,
            theme: .dark,
            onboardingCompleted: true,
            skipPolishingForDefault: false
        )
        context.insert(settings)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<AppSettings>()).first!
        XCTAssertEqual(fetched.language, "ja")
        XCTAssertEqual(fetched.recentLanguages, ["ja", "en", "fr"])
        XCTAssertEqual(fetched.defaultPrompt, "Custom")
        XCTAssertEqual(fetched.activationKey, "optionR")
        XCTAssertEqual(fetched.maxRecordingDuration, 60)
        XCTAssertFalse(fetched.audioFeedback)
        XCTAssertTrue(fetched.launchAtLogin)
        XCTAssertEqual(fetched.resultsWindowPosition, .bottomRight)
        XCTAssertEqual(fetched.theme, .dark)
        XCTAssertTrue(fetched.onboardingCompleted)
        XCTAssertFalse(fetched.skipPolishingForDefault)
    }

    // MARK: - Multiple settings instances

    func testMultipleSettingsInContainer() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        let s1 = AppSettings(language: "en")
        let s2 = AppSettings(language: "fr")
        context.insert(s1)
        context.insert(s2)
        try context.save()

        let count = try context.fetchCount(FetchDescriptor<AppSettings>())
        XCTAssertEqual(count, 2)
    }

    // MARK: - detectSystemLanguage

    func testDetectSystemLanguageNeverEmpty() {
        let lang = AppSettings.detectSystemLanguage()
        XCTAssertFalse(lang.isEmpty)
    }

    func testDetectSystemLanguageIsTwoCharCode() {
        let lang = AppSettings.detectSystemLanguage()
        XCTAssertEqual(lang.count, 2)
    }
}
