import XCTest
@testable import Voicr_Desktop

final class SnippetValidationTests: XCTestCase {

    // MARK: - Valid Cases

    func testValidShortest() {
        XCTAssertNil(SnippetValidation.validate(trigger: "ab", expansion: "x", existingTriggers: []))
    }

    func testValidLongest() {
        let trigger = String(repeating: "a", count: 30)
        XCTAssertNil(SnippetValidation.validate(trigger: trigger, expansion: "x", existingTriggers: []))
    }

    func testValidWithExistingDifferentTrigger() {
        XCTAssertNil(SnippetValidation.validate(
            trigger: "addr",
            expansion: "x",
            existingTriggers: ["sig", "phone"]
        ))
    }

    func testValidMultilineExpansion() {
        XCTAssertNil(SnippetValidation.validate(
            trigger: "addr",
            expansion: "line1\nline2",
            existingTriggers: []
        ))
    }

    // MARK: - Trigger Length

    func testTriggerTooShortSingleChar() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "a", expansion: "x", existingTriggers: []),
            .triggerTooShort
        )
    }

    func testTriggerTooShortEmpty() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "", expansion: "x", existingTriggers: []),
            .triggerTooShort
        )
    }

    func testTriggerTooLong() {
        let trigger = String(repeating: "a", count: 31)
        XCTAssertEqual(
            SnippetValidation.validate(trigger: trigger, expansion: "x", existingTriggers: []),
            .triggerTooLong
        )
    }

    // MARK: - Trigger Whitespace / Boundary Chars

    func testTriggerWithSpace() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "hi there", expansion: "x", existingTriggers: []),
            .triggerHasWhitespace
        )
    }

    func testTriggerWithTab() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "hi\tthere", expansion: "x", existingTriggers: []),
            .triggerHasWhitespace
        )
    }

    func testTriggerWithNewline() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "hi\nthere", expansion: "x", existingTriggers: []),
            .triggerHasWhitespace
        )
    }

    func testTriggerWithDot() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "a.b", expansion: "x", existingTriggers: []),
            .triggerHasBoundaryChar
        )
    }

    func testTriggerWithComma() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "a,b", expansion: "x", existingTriggers: []),
            .triggerHasBoundaryChar
        )
    }

    func testTriggerWithSemicolon() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "a;b", expansion: "x", existingTriggers: []),
            .triggerHasBoundaryChar
        )
    }

    func testTriggerWithExclamation() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "wow!", expansion: "x", existingTriggers: []),
            .triggerHasBoundaryChar
        )
    }

    func testTriggerWithQuote() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "a\"b", expansion: "x", existingTriggers: []),
            .triggerHasBoundaryChar
        )
    }

    // MARK: - Expansion

    func testExpansionEmpty() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "addr", expansion: "", existingTriggers: []),
            .expansionEmpty
        )
    }

    func testExpansionWhitespaceOnly() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "addr", expansion: "   ", existingTriggers: []),
            .expansionEmpty
        )
    }

    func testExpansionNewlinesOnly() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "addr", expansion: "\n\n", existingTriggers: []),
            .expansionEmpty
        )
    }

    // MARK: - Duplicate Triggers

    func testDuplicateTrigger() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "addr", expansion: "x", existingTriggers: ["addr"]),
            .triggerDuplicate
        )
    }

    func testDuplicateAmongMany() {
        XCTAssertEqual(
            SnippetValidation.validate(trigger: "addr", expansion: "x", existingTriggers: ["sig", "addr", "phone"]),
            .triggerDuplicate
        )
    }

    // MARK: - isValid convenience

    func testIsValidConvenience() {
        XCTAssertTrue(SnippetValidation.isValid(trigger: "addr", expansion: "x", existingTriggers: []))
        XCTAssertFalse(SnippetValidation.isValid(trigger: "a", expansion: "x", existingTriggers: []))
    }
}
