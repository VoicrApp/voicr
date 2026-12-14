import XCTest
@testable import Voicr_Desktop

@MainActor
final class SettingsManagerExtendedTests: XCTestCase {

    // MARK: - Multiple rules with same target

    func testFirstMatchingRuleWins() {
        let manager = SettingsManager.shared
        let rule1 = Rule(name: "Mail 1", target: "com.apple.mail", prompt: "First prompt")
        let rule2 = Rule(name: "Mail 2", target: "com.apple.mail", prompt: "Second prompt")
        manager.sync(settings: nil, rules: [rule1, rule2])

        let context = AppContext(
            bundleIdentifier: "com.apple.mail",
            appName: "Mail",
        )

        XCTAssertEqual(manager.getPromptForContext(context), "First prompt")
    }

    // MARK: - Mixed enabled/disabled rules

    func testDisabledRuleSkippedToEnabled() {
        let manager = SettingsManager.shared
        let disabledRule = Rule(name: "Mail Disabled", target: "com.apple.mail", prompt: "Disabled", isEnabled: false)
        let enabledRule = Rule(name: "Mail Enabled", target: "com.apple.mail", prompt: "Enabled")
        manager.sync(settings: nil, rules: [disabledRule, enabledRule])

        let context = AppContext(
            bundleIdentifier: "com.apple.mail",
            appName: "Mail",
        )

        XCTAssertEqual(manager.getPromptForContext(context), "Enabled")
    }

    func testAllRulesDisabledFallsToDefault() {
        let manager = SettingsManager.shared
        let settings = AppSettings(defaultPrompt: "Default fallback")
        let disabledRule = Rule(name: "Mail", target: "com.apple.mail", prompt: "Disabled", isEnabled: false)
        manager.sync(settings: settings, rules: [disabledRule])

        let context = AppContext(
            bundleIdentifier: "com.apple.mail",
            appName: "Mail",
        )

        XCTAssertEqual(manager.getPromptForContext(context), "Default fallback")
    }

    // MARK: - shouldSkipPolishing edge cases

    func testShouldSkipPolishingDisabledRuleStillChecksGlobal() {
        let manager = SettingsManager.shared
        let settings = AppSettings(skipPolishingForDefault: true)
        let disabledRule = Rule(name: "Mail", target: "com.apple.mail", prompt: "P", isEnabled: false)
        manager.sync(settings: settings, rules: [disabledRule])

        let context = AppContext(
            bundleIdentifier: "com.apple.mail",
            appName: "Mail",
        )

        // Disabled rule doesn't match, so it checks global setting
        XCTAssertTrue(manager.shouldSkipPolishing(for: context))
    }

    func testShouldSkipPolishingNilBundleId() {
        let manager = SettingsManager.shared
        let settings = AppSettings(skipPolishingForDefault: true)
        manager.sync(settings: settings, rules: [])

        let context = AppContext(
            bundleIdentifier: nil,
            appName: nil,
        )

        XCTAssertTrue(manager.shouldSkipPolishing(for: context))
    }

    // MARK: - Sync replaces rules

    func testSyncReplacesRules() {
        let manager = SettingsManager.shared
        let rule1 = Rule(name: "Slack", target: "com.tinyspeck.slackmacgap", prompt: "Casual")
        manager.sync(settings: nil, rules: [rule1])

        let slackContext = AppContext(
            bundleIdentifier: "com.tinyspeck.slackmacgap",
            appName: "Slack",
        )
        XCTAssertNotNil(manager.getRule(for: slackContext))

        // Re-sync with empty rules
        manager.sync(settings: nil, rules: [])
        XCTAssertNil(manager.getRule(for: slackContext))
    }

    // MARK: - Sync preserves previous settings when nil

    func testSyncPreservesAudioFeedbackWhenNil() {
        let manager = SettingsManager.shared
        let settings = AppSettings(audioFeedback: false)
        manager.sync(settings: settings, rules: [])
        XCTAssertFalse(manager.audioFeedback)

        manager.sync(settings: nil, rules: [])
        XCTAssertFalse(manager.audioFeedback)
    }

    // MARK: - Case insensitive rule matching via context

    func testGetRuleCaseInsensitiveBundleId() {
        let manager = SettingsManager.shared
        let rule = Rule(name: "Mail", target: "com.apple.Mail", prompt: "Formal")
        manager.sync(settings: nil, rules: [rule])

        let context = AppContext(
            bundleIdentifier: "com.apple.mail",
            appName: "Mail",
        )

        XCTAssertNotNil(manager.getRule(for: context))
    }

    // MARK: - Singleton

    func testSingleton() {
        let a = SettingsManager.shared
        let b = SettingsManager.shared
        XCTAssertTrue(a === b)
    }
}
