import XCTest
@testable import Voicr_Desktop

@MainActor
final class AppStateTests: XCTestCase {

    // MARK: - RecordingStatus

    func testRecordingStatusEquality() {
        XCTAssertEqual(AppState.RecordingStatus.idle, .idle)
        XCTAssertEqual(AppState.RecordingStatus.recording, .recording)
        XCTAssertEqual(AppState.RecordingStatus.processing, .processing)
        XCTAssertEqual(AppState.RecordingStatus.error("test"), .error("test"))
    }

    func testRecordingStatusInequalityDifferentErrors() {
        XCTAssertNotEqual(AppState.RecordingStatus.error("a"), .error("b"))
    }

    func testRecordingStatusInequalityDifferentStates() {
        XCTAssertNotEqual(AppState.RecordingStatus.idle, .recording)
        XCTAssertNotEqual(AppState.RecordingStatus.recording, .processing)
    }

    // MARK: - Initial State

    func testInitialRecordingStatus() {
        let state = AppState()
        XCTAssertEqual(state.recordingStatus, .idle)
    }

    func testInitialLastError() {
        let state = AppState()
        XCTAssertNil(state.lastError)
    }

    func testInitialLastResult() {
        let state = AppState()
        XCTAssertNil(state.lastResult)
    }

    func testInitialModelContainer() {
        let state = AppState()
        XCTAssertNil(state.modelContainer)
    }

    // MARK: - Clear Error

    func testClearErrorResetsToIdle() {
        let state = AppState()
        // Manually set error state for testing
        state.recordingStatus = .error("Test error")
        state.lastError = "Test error"

        state.clearError()

        XCTAssertEqual(state.recordingStatus, .idle)
        XCTAssertNil(state.lastError)
    }

    func testClearErrorWhenNoError() {
        let state = AppState()
        state.clearError()
        XCTAssertEqual(state.recordingStatus, .idle)
        XCTAssertNil(state.lastError)
    }

    func testClearErrorFromNonErrorState() {
        let state = AppState()
        state.recordingStatus = .recording
        state.clearError()
        // Should not change recording state
        XCTAssertEqual(state.recordingStatus, .recording)
    }

    // MARK: - Start Recording Guards

    func testStartRecordingNotCalledWhenRecording() {
        let state = AppState()
        state.recordingStatus = .recording

        state.startRecording()
        // Should still be recording (not re-entered)
        XCTAssertEqual(state.recordingStatus, .recording)
    }

    func testStartRecordingNotCalledWhenProcessing() {
        let state = AppState()
        state.recordingStatus = .processing

        state.startRecording()
        XCTAssertEqual(state.recordingStatus, .processing)
    }

    // MARK: - Stop Recording Guards

    func testStopRecordingNotCalledWhenIdle() {
        let state = AppState()
        state.stopRecording()
        XCTAssertEqual(state.recordingStatus, .idle)
    }

    func testStopRecordingNotCalledWhenProcessing() {
        let state = AppState()
        state.recordingStatus = .processing
        state.stopRecording()
        XCTAssertEqual(state.recordingStatus, .processing)
    }

    // MARK: - Cancel Recording

    func testCancelRecording() {
        let state = AppState()
        state.cancelRecording()
        // Should eventually go to idle (async)
        // Verify it doesn't crash
    }

    // MARK: - Services Initialized

    func testServicesExist() {
        let state = AppState()
        XCTAssertNotNil(state.recordingService)
        XCTAssertNotNil(state.contextDetector)
        XCTAssertNotNil(state.soundService)
    }

    // MARK: - DictationResult

    func testDictationResultPolished() {
        let result = DictationResult(
            content: "Hello, world.",
            transcription: "hello world",
            wasPolished: true
        )
        XCTAssertEqual(result.content, "Hello, world.")
        XCTAssertEqual(result.transcription, "hello world")
        XCTAssertTrue(result.wasPolished)
    }

    /// The no-AI path: content IS the transcript, and nothing claims otherwise.
    func testDictationResultRaw() {
        let result = DictationResult.raw("hello world")
        XCTAssertEqual(result.content, "hello world")
        XCTAssertEqual(result.content, result.transcription)
        XCTAssertFalse(result.wasPolished)
    }
}
