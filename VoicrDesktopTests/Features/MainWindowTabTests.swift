import XCTest
@testable import Voicr_Desktop

final class MainWindowTabTests: XCTestCase {

    // MARK: - CaseIterable

    func testAllCasesCount() {
        XCTAssertEqual(MainWindowTab.allCases.count, 8)
    }

    func testAllCasesContainsExpected() {
        let cases = MainWindowTab.allCases
        XCTAssertTrue(cases.contains(.status))
        XCTAssertTrue(cases.contains(.history))
        XCTAssertTrue(cases.contains(.notes))
        XCTAssertTrue(cases.contains(.rules))
        XCTAssertTrue(cases.contains(.corrections))
        XCTAssertTrue(cases.contains(.snippets))
        XCTAssertTrue(cases.contains(.settings))
        XCTAssertTrue(cases.contains(.howToUse))
    }

    // MARK: - Raw Values

    func testRawValues() {
        XCTAssertEqual(MainWindowTab.status.rawValue, "status")
        XCTAssertEqual(MainWindowTab.history.rawValue, "history")
        XCTAssertEqual(MainWindowTab.notes.rawValue, "notes")
        XCTAssertEqual(MainWindowTab.rules.rawValue, "rules")
        XCTAssertEqual(MainWindowTab.corrections.rawValue, "corrections")
        XCTAssertEqual(MainWindowTab.snippets.rawValue, "snippets")
        XCTAssertEqual(MainWindowTab.settings.rawValue, "settings")
        XCTAssertEqual(MainWindowTab.howToUse.rawValue, "howToUse")
    }

    // MARK: - Init from Raw Value

    func testInitFromRawValue() {
        XCTAssertEqual(MainWindowTab(rawValue: "status"), .status)
        XCTAssertEqual(MainWindowTab(rawValue: "history"), .history)
        XCTAssertEqual(MainWindowTab(rawValue: "notes"), .notes)
        XCTAssertEqual(MainWindowTab(rawValue: "rules"), .rules)
        XCTAssertEqual(MainWindowTab(rawValue: "corrections"), .corrections)
        XCTAssertEqual(MainWindowTab(rawValue: "snippets"), .snippets)
        XCTAssertEqual(MainWindowTab(rawValue: "settings"), .settings)
        XCTAssertEqual(MainWindowTab(rawValue: "howToUse"), .howToUse)
    }

    func testInitFromInvalidRawValue() {
        XCTAssertNil(MainWindowTab(rawValue: "unknown"))
        // The Language Tutor tab was removed in 3.0; its raw value must not resolve.
        XCTAssertNil(MainWindowTab(rawValue: "languageTutor"))
        XCTAssertNil(MainWindowTab(rawValue: ""))
    }
}
