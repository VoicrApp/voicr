import XCTest
import SwiftData
@testable import Voicr_Desktop

final class RuleExtendedTests: XCTestCase {

    // MARK: - Init edge cases

    func testInitSetsUniqueIds() {
        let r1 = Rule(name: "A", target: "com.a", prompt: "P")
        let r2 = Rule(name: "A", target: "com.a", prompt: "P")
        XCTAssertNotEqual(r1.id, r2.id)
    }

    func testInitWithCustomId() {
        let id = UUID()
        let rule = Rule(id: id, name: "Test", target: "com.test", prompt: "P")
        XCTAssertEqual(rule.id, id)
    }

    func testInitSetsCreatedAt() {
        let before = Date()
        let rule = Rule(name: "Test", target: "com.test", prompt: "P")
        let after = Date()
        XCTAssertGreaterThanOrEqual(rule.createdAt, before)
        XCTAssertLessThanOrEqual(rule.createdAt, after)
    }

    func testInitSetsUpdatedAt() {
        let before = Date()
        let rule = Rule(name: "Test", target: "com.test", prompt: "P")
        let after = Date()
        XCTAssertGreaterThanOrEqual(rule.updatedAt, before)
        XCTAssertLessThanOrEqual(rule.updatedAt, after)
    }

    func testInitWithCustomDates() {
        let date = Date(timeIntervalSince1970: 1000)
        let rule = Rule(
            name: "Test", target: "com.test", prompt: "P",
            createdAt: date, updatedAt: date
        )
        XCTAssertEqual(rule.createdAt, date)
        XCTAssertEqual(rule.updatedAt, date)
    }

    // MARK: - Matching edge cases

    func testMatchesEmptyTarget() {
        let rule = Rule(name: "Test", target: "", prompt: "P")
        XCTAssertTrue(rule.matches(bundleId: ""))
    }

    func testMatchesEmptyBundleIdVsNonEmptyTarget() {
        let rule = Rule(name: "Test", target: "com.test", prompt: "P")
        XCTAssertFalse(rule.matches(bundleId: ""))
    }

    func testMatchesMixedCaseComplex() {
        let rule = Rule(name: "Test", target: "Com.Apple.Mail", prompt: "P")
        XCTAssertTrue(rule.matches(bundleId: "com.apple.mail"))
        XCTAssertTrue(rule.matches(bundleId: "COM.APPLE.MAIL"))
        XCTAssertTrue(rule.matches(bundleId: "Com.Apple.Mail"))
    }

    // MARK: - Property mutation

    func testEnableDisableRule() {
        let rule = Rule(name: "Test", target: "com.test", prompt: "P")
        XCTAssertTrue(rule.isEnabled)

        rule.isEnabled = false
        XCTAssertFalse(rule.isEnabled)
        XCTAssertFalse(rule.matches(bundleId: "com.test"))

        rule.isEnabled = true
        XCTAssertTrue(rule.matches(bundleId: "com.test"))
    }

    func testUpdatePrompt() {
        let rule = Rule(name: "Test", target: "com.test", prompt: "Original")
        rule.prompt = "Updated"
        XCTAssertEqual(rule.prompt, "Updated")
    }

    func testUpdateName() {
        let rule = Rule(name: "Old Name", target: "com.test", prompt: "P")
        rule.name = "New Name"
        XCTAssertEqual(rule.name, "New Name")
    }

    // MARK: - SwiftData persistence edge cases

    func testPersistMultipleRules() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        for i in 0..<5 {
            let rule = Rule(name: "Rule \(i)", target: "com.app\(i)", prompt: "Prompt \(i)")
            context.insert(rule)
        }
        try context.save()

        let count = try context.fetchCount(FetchDescriptor<Rule>())
        XCTAssertEqual(count, 5)
    }

    func testDeleteRule() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        let rule = Rule(name: "Delete Me", target: "com.test", prompt: "P")
        context.insert(rule)
        try context.save()

        context.delete(rule)
        try context.save()

        let count = try context.fetchCount(FetchDescriptor<Rule>())
        XCTAssertEqual(count, 0)
    }

    func testPersistDisabledRule() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        let rule = Rule(name: "Disabled", target: "com.test", prompt: "P", isEnabled: false)
        context.insert(rule)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<Rule>()).first!
        XCTAssertFalse(fetched.isEnabled)
    }
}
