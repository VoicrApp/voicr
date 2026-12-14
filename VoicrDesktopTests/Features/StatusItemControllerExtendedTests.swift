import XCTest
@testable import Voicr_Desktop

@MainActor
final class StatusItemControllerExtendedTests: XCTestCase {

    // MARK: - State transition sequences

    func testRecordingToProcessingToIdle() {
        let controller = StatusItemController()
        controller.setStatus(.recording)
        XCTAssertEqual(controller.visualState, .recording)

        controller.setStatus(.processing)
        XCTAssertEqual(controller.visualState, .processing)

        controller.setStatus(.idle)
        // From processing -> idle shows completed transient
        XCTAssertEqual(controller.visualState, .completed)
    }

    func testRecordingNoteToProcessingToIdle() {
        let controller = StatusItemController()
        controller.setStatus(.recordingNote)
        XCTAssertEqual(controller.visualState, .recordingNote)

        controller.setStatus(.processing)
        XCTAssertEqual(controller.visualState, .processing)

        controller.setStatus(.idle)
        XCTAssertEqual(controller.visualState, .completed)
    }

    func testIdleToIdleNoChange() {
        let controller = StatusItemController()
        controller.setStatus(.idle)
        XCTAssertEqual(controller.visualState, .idle)
    }

    func testErrorIsTransient() {
        let controller = StatusItemController()
        controller.setStatus(.error)
        XCTAssertEqual(controller.visualState, .error)
        // After timer fires it should go back to idle, but we can't test timer easily
    }

    func testCompletedIsTransient() {
        let controller = StatusItemController()
        controller.setStatus(.completed)
        XCTAssertEqual(controller.visualState, .completed)
    }

    // MARK: - Multiple rapid state changes

    func testRapidStateChanges() {
        let controller = StatusItemController()
        controller.setStatus(.recording)
        controller.setStatus(.recordingNote)
        controller.setStatus(.processing)
        controller.setStatus(.error)
        XCTAssertEqual(controller.visualState, .error)
    }

    func testProcessingToError() {
        let controller = StatusItemController()
        controller.setStatus(.processing)
        controller.setStatus(.error)
        XCTAssertEqual(controller.visualState, .error)
    }

    func testRecordingToError() {
        let controller = StatusItemController()
        controller.setStatus(.recording)
        controller.setStatus(.error)
        XCTAssertEqual(controller.visualState, .error)
    }

    // MARK: - Idle from non-processing doesn't show completed

    func testIdleFromRecordingShowsIdle() {
        let controller = StatusItemController()
        controller.setStatus(.recording)
        controller.setStatus(.idle)
        XCTAssertEqual(controller.visualState, .idle)
    }

    func testIdleFromRecordingNoteShowsIdle() {
        let controller = StatusItemController()
        controller.setStatus(.recordingNote)
        controller.setStatus(.idle)
        XCTAssertEqual(controller.visualState, .idle)
    }

    // MARK: - Idle from completed/error stays as transient

    func testIdleFromErrorKeepsError() {
        let controller = StatusItemController()
        controller.setStatus(.error)
        XCTAssertEqual(controller.visualState, .error)
        // Setting idle while in error/completed transient state:
        // completed/error are not processing, not recording => idle
        controller.setStatus(.idle)
        // visualState is .error (transient), idle doesn't transition from completed/error
        // Actually per the code: if visualState != .completed && visualState != .error => setVisualState(.idle)
        // So from .error, idle is a no-op
        XCTAssertEqual(controller.visualState, .error)
    }

    func testIdleFromCompletedKeepsCompleted() {
        let controller = StatusItemController()
        controller.setStatus(.completed)
        controller.setStatus(.idle)
        // From completed, idle is a no-op per the guard
        XCTAssertEqual(controller.visualState, .completed)
    }

    // MARK: - Cleanup is safe to call multiple times

    func testCleanupMultipleTimes() {
        let controller = StatusItemController()
        controller.setStatus(.recording)
        controller.cleanup()
        controller.cleanup()
        // Should not crash
    }

    func testCleanupFromIdle() {
        let controller = StatusItemController()
        controller.cleanup()
        // Should not crash even without active timers
    }

    // MARK: - Status item button image changes

    func testStatusItemHasImageAfterRecording() {
        let controller = StatusItemController()
        controller.setStatus(.recording)
        XCTAssertNotNil(controller.statusItem.button?.image)
    }

    func testStatusItemHasImageAfterProcessing() {
        let controller = StatusItemController()
        controller.setStatus(.processing)
        XCTAssertNotNil(controller.statusItem.button?.image)
    }

    func testStatusItemImageIsTemplateOnlyWhenIdle() {
        let controller = StatusItemController()
        // Idle = template image (follows system appearance)
        XCTAssertTrue(controller.statusItem.button?.image?.isTemplate ?? false)

        // Recording = non-template (colored)
        controller.setStatus(.recording)
        XCTAssertFalse(controller.statusItem.button?.image?.isTemplate ?? true)
    }
}
