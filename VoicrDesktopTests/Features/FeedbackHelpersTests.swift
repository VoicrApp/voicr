import XCTest
@testable import Voicr_Desktop

final class FeedbackHelpersTests: XCTestCase {

    // MARK: - isMessageEmpty

    func testEmptyStringIsEmpty() {
        XCTAssertTrue(FeedbackHelpers.isMessageEmpty(""))
    }

    func testWhitespaceOnlyIsEmpty() {
        XCTAssertTrue(FeedbackHelpers.isMessageEmpty("   "))
    }

    func testNewlineOnlyIsEmpty() {
        XCTAssertTrue(FeedbackHelpers.isMessageEmpty("\n\n"))
    }

    func testTabOnlyIsEmpty() {
        XCTAssertTrue(FeedbackHelpers.isMessageEmpty("\t"))
    }

    func testMixedWhitespaceIsEmpty() {
        XCTAssertTrue(FeedbackHelpers.isMessageEmpty(" \n\t "))
    }

    func testNonEmptyMessage() {
        XCTAssertFalse(FeedbackHelpers.isMessageEmpty("Hello"))
    }

    func testMessageWithLeadingWhitespace() {
        XCTAssertFalse(FeedbackHelpers.isMessageEmpty("  Hello"))
    }

    func testMessageWithTrailingWhitespace() {
        XCTAssertFalse(FeedbackHelpers.isMessageEmpty("Hello  "))
    }

    func testSingleCharacterNotEmpty() {
        XCTAssertFalse(FeedbackHelpers.isMessageEmpty("x"))
    }

    // MARK: - buildMailtoURL

    func testBuildMailtoURLBasic() {
        let url = FeedbackHelpers.buildMailtoURL(
            to: "test@example.com",
            subject: "Hello",
            body: "World"
        )
        XCTAssertNotNil(url)
        XCTAssertTrue(url!.absoluteString.hasPrefix("mailto:test@example.com"))
        XCTAssertTrue(url!.absoluteString.contains("subject=Hello"))
        XCTAssertTrue(url!.absoluteString.contains("body=World"))
    }

    func testBuildMailtoURLWithSpecialCharacters() {
        let url = FeedbackHelpers.buildMailtoURL(
            to: "test@example.com",
            subject: "Bug Report",
            body: "I found a bug!"
        )
        XCTAssertNotNil(url)
        XCTAssertTrue(url!.absoluteString.contains("subject=Bug%20Report"))
    }

    func testBuildMailtoURLWithEmptyBody() {
        let url = FeedbackHelpers.buildMailtoURL(
            to: "test@example.com",
            subject: "Test",
            body: ""
        )
        XCTAssertNotNil(url)
        XCTAssertTrue(url!.absoluteString.contains("body="))
    }

    func testBuildMailtoURLScheme() {
        let url = FeedbackHelpers.buildMailtoURL(
            to: "a@b.com",
            subject: "S",
            body: "B"
        )
        XCTAssertNotNil(url)
        XCTAssertEqual(url!.scheme, "mailto")
    }

    func testBuildMailtoURLWithMultilineBody() {
        let url = FeedbackHelpers.buildMailtoURL(
            to: "test@example.com",
            subject: "Feedback",
            body: "Line 1\nLine 2\nLine 3"
        )
        XCTAssertNotNil(url)
    }

    func testBuildMailtoURLWithUnicodeBody() {
        let url = FeedbackHelpers.buildMailtoURL(
            to: "test@example.com",
            subject: "Feedback",
            body: "Great app! 🎉"
        )
        XCTAssertNotNil(url)
    }
}
