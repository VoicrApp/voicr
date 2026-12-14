import XCTest
@testable import Voicr_Desktop

@MainActor
final class SettingsManagerTests: XCTestCase {

    // MARK: - Default Values

    func testDefaultLanguage() {
        let manager = SettingsManager.shared
        // Should be a supported language code
        XCTAssertTrue(SupportedLanguage.allCodes.contains(manager.currentLanguage))
    }

    func testDefaultPrompt() {
        let manager = SettingsManager.shared
        XCTAssertEqual(manager.defaultPrompt, "Rewrite this clearly and professionally")
    }

    // MARK: - Sync Settings

    func testSyncWithSettings() {
        let manager = SettingsManager.shared
        let settings = AppSettings(
            language: "fr",
            defaultPrompt: "Custom prompt",
            audioFeedback: false,
            skipPolishingForDefault: false,
            muteAudioWhileRecording: false
        )

        manager.sync(settings: settings, rules: [])

        XCTAssertEqual(manager.currentLanguage, "fr")
        XCTAssertEqual(manager.defaultPrompt, "Custom prompt")
        XCTAssertFalse(manager.audioFeedback)
        XCTAssertFalse(manager.skipPolishingForDefault)
        XCTAssertFalse(manager.muteAudioWhileRecording)
    }

    func testSyncNeverExposesDefaultPromptBeyondMaximumLength() {
        let manager = SettingsManager.shared
        let settings = AppSettings(
            defaultPrompt: String(repeating: "a", count: DefaultPromptValidation.maxLength + 1)
        )

        manager.sync(settings: settings, rules: [])

        XCTAssertEqual(manager.defaultPrompt.count, DefaultPromptValidation.maxLength)
    }

    func testSyncWithNilSettings() {
        let manager = SettingsManager.shared

        // Set known state first
        let settings = AppSettings(language: "de", defaultPrompt: "German prompt")
        manager.sync(settings: settings, rules: [])
        XCTAssertEqual(manager.currentLanguage, "de")

        // Sync with nil should not change values
        manager.sync(settings: nil, rules: [])
        XCTAssertEqual(manager.currentLanguage, "de")
    }

    // MARK: - Rule Matching

    func testGetPromptForContextWithMatchingRule() {
        let manager = SettingsManager.shared
        let slackRule = Rule(
            name: "Slack",
            target: "com.tinyspeck.slackmacgap",
            prompt: "Be casual and friendly"
        )
        manager.sync(settings: nil, rules: [slackRule])

        let context = AppContext(
            bundleIdentifier: "com.tinyspeck.slackmacgap",
            appName: "Slack",
        )

        XCTAssertEqual(manager.getPromptForContext(context), "Be casual and friendly")
    }

    func testGetPromptForContextNoMatch() {
        let manager = SettingsManager.shared
        let settings = AppSettings(defaultPrompt: "Default prompt here")
        let slackRule = Rule(
            name: "Slack",
            target: "com.tinyspeck.slackmacgap",
            prompt: "Be casual"
        )
        manager.sync(settings: settings, rules: [slackRule])

        let context = AppContext(
            bundleIdentifier: "com.apple.safari",
            appName: "Safari",
        )

        XCTAssertEqual(manager.getPromptForContext(context), "Default prompt here")
    }

    func testGetPromptForContextNilBundleId() {
        let manager = SettingsManager.shared
        let settings = AppSettings(defaultPrompt: "Fallback prompt")
        manager.sync(settings: settings, rules: [])

        let context = AppContext(
            bundleIdentifier: nil,
            appName: nil,
        )

        XCTAssertEqual(manager.getPromptForContext(context), "Fallback prompt")
    }

    func testGetPromptForContextDisabledRule() {
        let manager = SettingsManager.shared
        let settings = AppSettings(defaultPrompt: "Default")
        let disabledRule = Rule(
            name: "Slack",
            target: "com.tinyspeck.slackmacgap",
            prompt: "Casual",
            isEnabled: false
        )
        manager.sync(settings: settings, rules: [disabledRule])

        let context = AppContext(
            bundleIdentifier: "com.tinyspeck.slackmacgap",
            appName: "Slack",
        )

        XCTAssertEqual(manager.getPromptForContext(context), "Default")
    }

    // MARK: - Get Rule

    func testGetRuleMatching() {
        let manager = SettingsManager.shared
        let rule = Rule(name: "Mail", target: "com.apple.mail", prompt: "Formal")
        manager.sync(settings: nil, rules: [rule])

        let context = AppContext(
            bundleIdentifier: "com.apple.mail",
            appName: "Mail",
        )

        XCTAssertNotNil(manager.getRule(for: context))
        XCTAssertEqual(manager.getRule(for: context)?.name, "Mail")
    }

    func testGetRuleNoMatch() {
        let manager = SettingsManager.shared
        manager.sync(settings: nil, rules: [])

        let context = AppContext(
            bundleIdentifier: "com.apple.safari",
            appName: "Safari",
        )

        XCTAssertNil(manager.getRule(for: context))
    }

    func testGetRuleNilBundleId() {
        let manager = SettingsManager.shared
        let rule = Rule(name: "Mail", target: "com.apple.mail", prompt: "Formal")
        manager.sync(settings: nil, rules: [rule])

        let context = AppContext(
            bundleIdentifier: nil,
            appName: nil,
        )

        XCTAssertNil(manager.getRule(for: context))
    }

    // MARK: - Should Skip Polishing

    func testShouldSkipPolishingWithMatchingRule() {
        let manager = SettingsManager.shared
        let settings = AppSettings(skipPolishingForDefault: true)
        let rule = Rule(name: "Mail", target: "com.apple.mail", prompt: "Formal")
        manager.sync(settings: settings, rules: [rule])

        let context = AppContext(
            bundleIdentifier: "com.apple.mail",
            appName: "Mail",
        )

        // Rule matches => never skip polishing
        XCTAssertFalse(manager.shouldSkipPolishing(for: context))
    }

    func testShouldSkipPolishingNoRuleSkipEnabled() {
        let manager = SettingsManager.shared
        let settings = AppSettings(skipPolishingForDefault: true)
        manager.sync(settings: settings, rules: [])

        let context = AppContext(
            bundleIdentifier: "com.apple.safari",
            appName: "Safari",
        )

        // No rule matches, skipPolishingForDefault is true
        XCTAssertTrue(manager.shouldSkipPolishing(for: context))
    }

    func testShouldSkipPolishingNoRuleSkipDisabled() {
        let manager = SettingsManager.shared
        let settings = AppSettings(skipPolishingForDefault: false)
        manager.sync(settings: settings, rules: [])

        let context = AppContext(
            bundleIdentifier: "com.apple.safari",
            appName: "Safari",
        )

        // No rule matches, skipPolishingForDefault is false
        XCTAssertFalse(manager.shouldSkipPolishing(for: context))
    }

    func testMultipleRulesFirstMatch() {
        let manager = SettingsManager.shared
        let rule1 = Rule(name: "Slack", target: "com.tinyspeck.slackmacgap", prompt: "Casual")
        let rule2 = Rule(name: "Mail", target: "com.apple.mail", prompt: "Formal")
        manager.sync(settings: nil, rules: [rule1, rule2])

        let slackContext = AppContext(
            bundleIdentifier: "com.tinyspeck.slackmacgap",
            appName: "Slack",
        )
        let mailContext = AppContext(
            bundleIdentifier: "com.apple.mail",
            appName: "Mail",
        )

        XCTAssertEqual(manager.getPromptForContext(slackContext), "Casual")
        XCTAssertEqual(manager.getPromptForContext(mailContext), "Formal")
    }
}
