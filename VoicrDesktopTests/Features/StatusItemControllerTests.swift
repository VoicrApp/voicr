import XCTest
@testable import Voicr_Desktop

@MainActor
final class StatusItemControllerTests: XCTestCase {

    // MARK: - Initial State

    func testInitialStateIsIdle() {
        let controller = StatusItemController()
        XCTAssertEqual(controller.visualState, .idle)
    }

    // MARK: - Visual State Enum

    func testVisualStateEquality() {
        XCTAssertEqual(StatusItemController.VisualState.idle, .idle)
        XCTAssertEqual(StatusItemController.VisualState.recording, .recording)
        XCTAssertEqual(StatusItemController.VisualState.recordingNote, .recordingNote)
        XCTAssertEqual(StatusItemController.VisualState.processing, .processing)
        XCTAssertEqual(StatusItemController.VisualState.completed, .completed)
        XCTAssertEqual(StatusItemController.VisualState.error, .error)
    }

    func testVisualStateInequality() {
        XCTAssertNotEqual(StatusItemController.VisualState.idle, .recording)
        XCTAssertNotEqual(StatusItemController.VisualState.recording, .processing)
    }

    // MARK: - State Transitions

    func testSetStatusRecording() {
        let controller = StatusItemController()
        controller.setStatus(.recording)
        XCTAssertEqual(controller.visualState, .recording)
    }

    func testSetStatusRecordingNote() {
        let controller = StatusItemController()
        controller.setStatus(.recordingNote)
        XCTAssertEqual(controller.visualState, .recordingNote)
    }

    func testSetStatusProcessing() {
        let controller = StatusItemController()
        controller.setStatus(.processing)
        XCTAssertEqual(controller.visualState, .processing)
    }

    /// Each status-item image change is a fenced round-trip to Control Center
    /// on macOS 26; redrawing the image for a spinner stalled the main thread
    /// for seconds. The spinner must be a Core Animation layer instead.
    func testProcessingSpinsWithCoreAnimationNotImageRedraws() {
        let controller = StatusItemController()
        controller.setStatus(.processing)
        XCTAssertTrue(controller.isSpinning)
        XCTAssertFalse(controller.hasRedrawTimer)
        controller.cleanup()
    }

    func testSpinnerStopsWhenProcessingEnds() {
        let controller = StatusItemController()
        controller.setStatus(.processing)
        controller.setStatus(.idle)
        XCTAssertEqual(controller.visualState, .completed)
        XCTAssertFalse(controller.isSpinning)
        controller.cleanup()
    }

    func testCleanupStopsSpinner() {
        let controller = StatusItemController()
        controller.setStatus(.processing)
        controller.cleanup()
        XCTAssertFalse(controller.isSpinning)
    }

    func testRecordingIconPulses() {
        let controller = StatusItemController()
        controller.setStatus(.recording)
        XCTAssertTrue(controller.hasRedrawTimer)
        XCTAssertFalse(controller.isSpinning)
        controller.cleanup()
    }

    func testSetStatusIdleFromRecording() {
        let controller = StatusItemController()
        controller.setStatus(.recording)
        controller.setStatus(.idle)
        // From recording, idle goes straight to idle (no transient)
        XCTAssertEqual(controller.visualState, .idle)
    }

    func testSetStatusIdleFromProcessingShowsCompleted() {
        let controller = StatusItemController()
        controller.setStatus(.processing)
        controller.setStatus(.idle)
        // From processing, idle should show transient completed state
        XCTAssertEqual(controller.visualState, .completed)
    }

    func testSetStatusError() {
        let controller = StatusItemController()
        controller.setStatus(.error)
        // Error is transient
        XCTAssertEqual(controller.visualState, .error)
    }

    func testSetStatusCompleted() {
        let controller = StatusItemController()
        controller.setStatus(.completed)
        // Completed is transient
        XCTAssertEqual(controller.visualState, .completed)
    }

    // MARK: - On Status Change Callback

    func testOnStatusChangeCallback() {
        let controller = StatusItemController()
        var callbackCalled = false
        controller.onStatusChange = { callbackCalled = true }

        controller.setStatus(.recording)
        XCTAssertTrue(callbackCalled)
    }

    func testOnStatusChangeCalledMultipleTimes() {
        let controller = StatusItemController()
        var callCount = 0
        controller.onStatusChange = { callCount += 1 }

        controller.setStatus(.recording)
        controller.setStatus(.processing)
        controller.setStatus(.idle)

        XCTAssertEqual(callCount, 3)
    }

    // MARK: - Cleanup

    func testCleanup() {
        let controller = StatusItemController()
        controller.setStatus(.recording)
        controller.cleanup()
        // Should not crash; timers should be invalidated
    }

    // MARK: - Status Item

    func testStatusItemExists() {
        let controller = StatusItemController()
        XCTAssertNotNil(controller.statusItem)
        XCTAssertNotNil(controller.statusItem.button)
    }

    func testStatusItemTooltip() {
        let controller = StatusItemController()
        XCTAssertEqual(controller.statusItem.button?.toolTip, "Voicr")
    }
}
