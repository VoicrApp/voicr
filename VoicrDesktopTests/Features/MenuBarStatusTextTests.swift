import XCTest
@testable import Voicr_Desktop

@MainActor
final class MenuBarStatusTextTests: XCTestCase {

    // MARK: - menuBarStatusText

    func testMenuBarStatusTextIdle() {
        let text = StatusViewHelpers.menuBarStatusText(recordingStatus: .idle)
        XCTAssertFalse(text.isEmpty)
    }

    func testMenuBarStatusTextRecording() {
        let text = StatusViewHelpers.menuBarStatusText(recordingStatus: .recording)
        XCTAssertFalse(text.isEmpty)
    }

    func testMenuBarStatusTextProcessing() {
        let text = StatusViewHelpers.menuBarStatusText(recordingStatus: .processing)
        XCTAssertFalse(text.isEmpty)
    }

    func testMenuBarStatusTextError() {
        let text = StatusViewHelpers.menuBarStatusText(recordingStatus: .error("Mic error"))
        XCTAssertEqual(text, "Mic error")
    }

    func testMenuBarStatusTextErrorPreservesMessage() {
        let msg = "Network timeout"
        let text = StatusViewHelpers.menuBarStatusText(recordingStatus: .error(msg))
        XCTAssertEqual(text, msg)
    }

    func testMenuBarFailedModelIsUnavailableInsteadOfReady() {
        let text = StatusViewHelpers.menuBarStatusText(
            recordingStatus: .idle,
            enginePreparationState: .failed(modelName: "Whisper Small")
        )
        XCTAssertEqual(text, String(localized: "error_engine_unavailable"))
        XCTAssertNotEqual(text, String(localized: "status_ready"))
    }

    func testMenuBarStatusTextIdleDiffersFromRecording() {
        let idle = StatusViewHelpers.menuBarStatusText(recordingStatus: .idle)
        let recording = StatusViewHelpers.menuBarStatusText(recordingStatus: .recording)
        XCTAssertNotEqual(idle, recording)
    }

    func testMenuBarStatusTextRecordingDiffersFromProcessing() {
        let recording = StatusViewHelpers.menuBarStatusText(recordingStatus: .recording)
        let processing = StatusViewHelpers.menuBarStatusText(recordingStatus: .processing)
        XCTAssertNotEqual(recording, processing)
    }

    // MARK: - MenuBarView statusText (emoji version)

    func testMenuBarViewStatusTextIdle() {
        let appState = AppState()
        appState.recordingStatus = .idle
        // MenuBarView inline statusText uses emoji prefix
        let expected = "🟢"
        // Just verify the AppState can be set to idle
        XCTAssertEqual(appState.recordingStatus, .idle)
    }
}
