import XCTest
import SwiftData
@testable import Voicr_Desktop

final class RuleTests: XCTestCase {

    // MARK: - Initialization

    func testInitWithDefaults() {
        let rule = Rule(name: "Slack", target: "com.tinyspeck.slackmacgap", prompt: "Be casual")

        XCTAssertFalse(rule.id.uuidString.isEmpty)
        XCTAssertEqual(rule.name, "Slack")
        XCTAssertEqual(rule.target, "com.tinyspeck.slackmacgap")
        XCTAssertEqual(rule.prompt, "Be casual")
        XCTAssertTrue(rule.isEnabled)
    }

    func testInitDisabled() {
        let rule = Rule(
            name: "Test",
            target: "com.test.app",
            prompt: "Test prompt",
            isEnabled: false
        )

        XCTAssertFalse(rule.isEnabled)
    }

    // MARK: - Matching

    func testMatchesExactBundleId() {
        let rule = Rule(name: "Mail", target: "com.apple.mail", prompt: "Formal")
        XCTAssertTrue(rule.matches(bundleId: "com.apple.mail"))
    }

    func testMatchesCaseInsensitive() {
        let rule = Rule(name: "Mail", target: "com.apple.Mail", prompt: "Formal")
        XCTAssertTrue(rule.matches(bundleId: "com.apple.mail"))
    }

    func testMatchesCaseInsensitiveReverse() {
        let rule = Rule(name: "Mail", target: "com.apple.mail", prompt: "Formal")
        XCTAssertTrue(rule.matches(bundleId: "COM.APPLE.MAIL"))
    }

    func testDoesNotMatchDifferentBundleId() {
        let rule = Rule(name: "Mail", target: "com.apple.mail", prompt: "Formal")
        XCTAssertFalse(rule.matches(bundleId: "com.apple.safari"))
    }

    func testDoesNotMatchNilBundleId() {
        let rule = Rule(name: "Mail", target: "com.apple.mail", prompt: "Formal")
        XCTAssertFalse(rule.matches(bundleId: nil))
    }

    func testDisabledRuleDoesNotMatch() {
        let rule = Rule(
            name: "Mail",
            target: "com.apple.mail",
            prompt: "Formal",
            isEnabled: false
        )
        XCTAssertFalse(rule.matches(bundleId: "com.apple.mail"))
    }

    // MARK: - SwiftData Persistence

    func testPersistence() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        let rule = Rule(name: "Slack", target: "com.tinyspeck.slackmacgap", prompt: "Casual tone")
        context.insert(rule)
        try context.save()

        let descriptor = FetchDescriptor<Rule>()
        let fetched = try context.fetch(descriptor)

        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.name, "Slack")
        XCTAssertEqual(fetched.first?.target, "com.tinyspeck.slackmacgap")
        XCTAssertEqual(fetched.first?.prompt, "Casual tone")
        XCTAssertTrue(fetched.first?.isEnabled ?? false)
    }
}
