import XCTest
@testable import Voicr_Desktop

@MainActor
final class ToastManagerTests: XCTestCase {

    private var manager: ToastManager { ToastManager.shared }

    override func tearDown() async throws {
        manager.dismiss()
        manager.levelProvider = nil
        try await super.tearDown()
    }

    func testListeningShowsPanelWithoutDismissTimer() {
        manager.update(.listening(isNote: false))
        XCTAssertEqual(manager.currentState, .listening(isNote: false))
        XCTAssertFalse(manager.hasScheduledDismiss)
        XCTAssertFalse(manager.isAcceptingMouseEvents)
    }

    func testProcessingStagesKeepPanelUpAndClickThrough() {
        manager.update(.listening(isNote: false))
        manager.update(.transcribing)
        XCTAssertEqual(manager.currentState, .transcribing)
        XCTAssertFalse(manager.hasScheduledDismiss)
        XCTAssertFalse(manager.isAcceptingMouseEvents)

        manager.update(.polishing(raw: "hello"))
        XCTAssertEqual(manager.currentState, .polishing(raw: "hello"))
        XCTAssertFalse(manager.hasScheduledDismiss)
        XCTAssertFalse(manager.isAcceptingMouseEvents)
    }

    func testFinalSchedulesDismissAndAcceptsMouse() {
        manager.update(.transcribing)
        manager.update(.final(.copied(text: "done")))
        XCTAssertEqual(manager.currentState, .final(.copied(text: "done")))
        XCTAssertTrue(manager.hasScheduledDismiss)
        XCTAssertTrue(manager.isAcceptingMouseEvents)
    }

    func testMessageSchedulesDismissButStaysClickThrough() {
        manager.update(.message("Didn't catch that", isError: false))
        XCTAssertTrue(manager.hasScheduledDismiss)
        XCTAssertFalse(manager.isAcceptingMouseEvents)
    }

    func testShowModeIsShortcutForFinal() {
        manager.show(mode: .noteSaved(text: "n"))
        XCTAssertEqual(manager.currentState, .final(.noteSaved(text: "n")))
    }

    func testNewRecordingOverFinalCancelsDismissTimer() {
        manager.update(.final(.copied(text: "old")))
        manager.update(.listening(isNote: true))
        XCTAssertEqual(manager.currentState, .listening(isNote: true))
        XCTAssertFalse(manager.hasScheduledDismiss)
        XCTAssertFalse(manager.isAcceptingMouseEvents)
    }

    func testDismissClearsState() {
        manager.update(.transcribing)
        manager.dismiss()
        XCTAssertNil(manager.currentState)
        XCTAssertFalse(manager.hasScheduledDismiss)
    }

    func testPanelGivesUpKeyStatusWhenNextDictationStarts() throws {
        manager.show(mode: .copied(text: "done"))
        manager.panelForTesting?.makeKey()
        try XCTSkipUnless(manager.isPanelKey, "makeKey has no effect in this test host")

        manager.update(.listening(isNote: false))
        XCTAssertFalse(manager.isPanelKey)
    }

    func testListeningPollsLevelProvider() async {
        let polled = expectation(description: "level provider polled")
        polled.assertForOverFulfill = false
        manager.levelProvider = {
            polled.fulfill()
            return 0.2
        }
        manager.update(.listening(isNote: false))
        await fulfillment(of: [polled], timeout: 1)
    }
}
