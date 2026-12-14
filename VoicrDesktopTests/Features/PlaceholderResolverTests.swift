import XCTest
@testable import Voicr_Desktop

final class PlaceholderResolverTests: XCTestCase {

    private let fixedDate = Date(timeIntervalSince1970: 1_715_500_000) // 2024-05-12 07:46:40 UTC
    private let enUS = Locale(identifier: "en_US")
    private let utc = TimeZone(identifier: "UTC")!

    // MARK: - {date}

    func testDateSubstituted() {
        let result = PlaceholderResolver.resolve(
            text: "d: {date}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: nil
        )
        XCTAssertFalse(result.contains("{date}"))
        XCTAssertTrue(result.hasPrefix("d: "))
        XCTAssertGreaterThan(result.count, "d: ".count)
    }

    func testDateExactFormatEnUS() {
        let result = PlaceholderResolver.resolve(
            text: "{date}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: nil
        )
        // en_US numeric date format is M/d/yyyy
        XCTAssertEqual(result, "5/12/2024")
    }

    // MARK: - {time}

    func testTimeSubstituted() {
        let result = PlaceholderResolver.resolve(
            text: "t: {time}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: nil
        )
        XCTAssertFalse(result.contains("{time}"))
        XCTAssertTrue(result.hasPrefix("t: "))
        XCTAssertGreaterThan(result.count, "t: ".count)
    }

    func testTimeExactFormatEnUS() {
        let result = PlaceholderResolver.resolve(
            text: "{time}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: nil
        )
        // en_US short time at 09:46:40 UTC → "7:46\u{202F}AM"
        XCTAssertEqual(result, "7:46\u{202F}AM")
    }

    // MARK: - {clipboard}

    func testClipboardSubstituted() {
        let result = PlaceholderResolver.resolve(
            text: "c: {clipboard}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: "foo"
        )
        XCTAssertEqual(result, "c: foo")
    }

    func testClipboardEmptyWhenNil() {
        let result = PlaceholderResolver.resolve(
            text: "c: {clipboard}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: nil
        )
        XCTAssertEqual(result, "c: ")
    }

    func testClipboardEmptyWhenEmptyString() {
        let result = PlaceholderResolver.resolve(
            text: "c: {clipboard}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: ""
        )
        XCTAssertEqual(result, "c: ")
    }

    func testClipboardWithMultilineContent() {
        let result = PlaceholderResolver.resolve(
            text: "c: {clipboard}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: "line1\nline2"
        )
        XCTAssertEqual(result, "c: line1\nline2")
    }

    // MARK: - No placeholders

    func testNoPlaceholders() {
        let result = PlaceholderResolver.resolve(
            text: "none here",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: "ignored"
        )
        XCTAssertEqual(result, "none here")
    }

    // MARK: - Multiple placeholders in one string

    func testMultiplePlaceholders() {
        let result = PlaceholderResolver.resolve(
            text: "{date} at {time} clip={clipboard}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: "value"
        )
        XCTAssertEqual(result, "5/12/2024 at 7:46\u{202F}AM clip=value")
    }

    // MARK: - Repeated placeholder

    func testRepeatedPlaceholder() {
        let result = PlaceholderResolver.resolve(
            text: "{date} and {date}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: nil
        )
        XCTAssertEqual(result, "5/12/2024 and 5/12/2024")
    }

    // MARK: - Double-brace edge case

    func testDoubleBrace() {
        // No escape syntax — the inner placeholder is substituted and the
        // outer braces remain.
        let result = PlaceholderResolver.resolve(
            text: "{{date}}",
            now: fixedDate,
            locale: enUS,
            timeZone: utc,
            clipboardString: nil
        )
        XCTAssertEqual(result, "{5/12/2024}")
    }
}
