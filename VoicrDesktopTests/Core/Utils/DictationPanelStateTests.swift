import XCTest
@testable import Voicr_Desktop

final class DictationPanelStateTests: XCTestCase {

    // MARK: - Auto-dismiss

    func testInFlightStatesNeverAutoDismiss() {
        XCTAssertNil(DictationPanelState.listening(isNote: false).autoDismissDelay)
        XCTAssertNil(DictationPanelState.listening(isNote: true).autoDismissDelay)
        XCTAssertNil(DictationPanelState.transcribing.autoDismissDelay)
        XCTAssertNil(DictationPanelState.polishing(raw: "hi").autoDismissDelay)
    }

    func testFinalDismissesAfterFiveSeconds() {
        XCTAssertEqual(DictationPanelState.final(.copied(text: "x")).autoDismissDelay, 5)
        XCTAssertEqual(DictationPanelState.final(.noteSaved(text: "x")).autoDismissDelay, 5)
    }

    func testInfoMessageIsShorterThanErrorMessage() {
        XCTAssertEqual(DictationPanelState.message("quiet", isError: false).autoDismissDelay, 1.5)
        XCTAssertEqual(DictationPanelState.message("boom", isError: true).autoDismissDelay, 3)
    }

    // MARK: - Interaction

    func testOnlyFinalIsInteractive() {
        XCTAssertTrue(DictationPanelState.final(.copied(text: "x")).isInteractive)
        XCTAssertFalse(DictationPanelState.listening(isNote: false).isInteractive)
        XCTAssertFalse(DictationPanelState.transcribing.isInteractive)
        XCTAssertFalse(DictationPanelState.polishing(raw: "x").isInteractive)
        XCTAssertFalse(DictationPanelState.message("x", isError: true).isInteractive)
    }

    // MARK: - Equality

    func testEqualityIncludesPayload() {
        XCTAssertEqual(DictationPanelState.polishing(raw: "a"), .polishing(raw: "a"))
        XCTAssertNotEqual(DictationPanelState.polishing(raw: "a"), .polishing(raw: "b"))
        XCTAssertNotEqual(DictationPanelState.final(.copied(text: "a")), .final(.noteSaved(text: "a")))
    }
}
