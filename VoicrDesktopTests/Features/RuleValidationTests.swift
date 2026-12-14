import XCTest
@testable import Voicr_Desktop

final class RuleValidationTests: XCTestCase {

    // MARK: - Valid Cases

    func testValidBundleIdAndPrompt() {
        XCTAssertTrue(RuleValidation.isValid(appBundleId: "com.test.app", prompt: "Write formally"))
    }

    func testValidWithLongPrompt() {
        let prompt = String(repeating: "a", count: 500)
        XCTAssertTrue(RuleValidation.isValid(appBundleId: "com.test.app", prompt: prompt))
    }

    func testValidWithMinimalInput() {
        XCTAssertTrue(RuleValidation.isValid(appBundleId: "x", prompt: "y"))
    }

    // MARK: - Invalid: Empty Bundle ID

    func testInvalidEmptyBundleId() {
        XCTAssertFalse(RuleValidation.isValid(appBundleId: "", prompt: "Write formally"))
    }

    // MARK: - Invalid: Empty/Whitespace Prompt

    func testInvalidEmptyPrompt() {
        XCTAssertFalse(RuleValidation.isValid(appBundleId: "com.test.app", prompt: ""))
    }

    func testInvalidWhitespaceOnlyPrompt() {
        XCTAssertFalse(RuleValidation.isValid(appBundleId: "com.test.app", prompt: "   "))
    }

    func testInvalidTabOnlyPrompt() {
        XCTAssertFalse(RuleValidation.isValid(appBundleId: "com.test.app", prompt: "\t"))
    }

    // MARK: - Invalid: Prompt Too Long

    func testInvalidPromptTooLong() {
        let prompt = String(repeating: "a", count: 501)
        XCTAssertFalse(RuleValidation.isValid(appBundleId: "com.test.app", prompt: prompt))
    }

    func testInvalidPromptWayTooLong() {
        let prompt = String(repeating: "a", count: 1000)
        XCTAssertFalse(RuleValidation.isValid(appBundleId: "com.test.app", prompt: prompt))
    }

    // MARK: - Both Invalid

    func testInvalidEmptyBoth() {
        XCTAssertFalse(RuleValidation.isValid(appBundleId: "", prompt: ""))
    }

    // MARK: - Edge Cases

    func testPromptWithLeadingTrailingSpaces() {
        // Prompt "  valid  " should be valid (trimmed is "valid")
        XCTAssertTrue(RuleValidation.isValid(appBundleId: "com.test.app", prompt: "  valid  "))
    }

    func testPromptExactly500Characters() {
        let prompt = String(repeating: "x", count: 500)
        XCTAssertTrue(RuleValidation.isValid(appBundleId: "com.test.app", prompt: prompt))
    }

    func testPromptExactly501Characters() {
        let prompt = String(repeating: "x", count: 501)
        XCTAssertFalse(RuleValidation.isValid(appBundleId: "com.test.app", prompt: prompt))
    }
}
