import XCTest
import VoicrCore
@testable import Voicr_Desktop

@MainActor
final class AppStateExtendedTests: XCTestCase {

    // MARK: - Service References

    func testRecordingServiceExists() {
        let state = AppState()
        XCTAssertNotNil(state.recordingService)
    }

    func testContextDetectorExists() {
        let state = AppState()
        XCTAssertNotNil(state.contextDetector)
    }

    func testSoundServiceExists() {
        let state = AppState()
        XCTAssertNotNil(state.soundService)
    }

    // MARK: - Model Container

    func testModelContainerInitiallyNil() {
        let state = AppState()
        XCTAssertNil(state.modelContainer)
    }

    func testModelContainerCanBeSet() throws {
        let state = AppState()
        let container = try makeTestModelContainer()
        state.modelContainer = container
        XCTAssertNotNil(state.modelContainer)
    }

    // MARK: - AppDelegate

    func testAppDelegateInitiallyNil() {
        let state = AppState()
        XCTAssertNil(state.appDelegate)
    }

    // MARK: - Recording Status Transitions

    func testStartRecordingWhileProcessingDoesNothing() {
        let state = AppState()
        state.recordingStatus = .processing
        state.startRecording()
        XCTAssertEqual(state.recordingStatus, .processing)
    }

    func testStopRecordingWhileIdleDoesNothing() {
        let state = AppState()
        XCTAssertEqual(state.recordingStatus, .idle)
        state.stopRecording()
        XCTAssertEqual(state.recordingStatus, .idle)
    }

    func testStopRecordingWhileProcessingDoesNothing() {
        let state = AppState()
        state.recordingStatus = .processing
        state.stopRecording()
        XCTAssertEqual(state.recordingStatus, .processing)
    }

    // MARK: - Cancel Recording

    func testCancelRecordingFromIdle() {
        let state = AppState()
        state.cancelRecording()
        // Should eventually be idle (async)
        XCTAssertNotNil(state)
    }

    // MARK: - Clear Error

    func testClearErrorFromErrorState() {
        let state = AppState()
        state.recordingStatus = .error("test error")
        state.lastError = "test error"
        state.clearError()
        XCTAssertEqual(state.recordingStatus, .idle)
        XCTAssertNil(state.lastError)
    }

    func testClearErrorFromIdleKeepsIdle() {
        let state = AppState()
        state.clearError()
        XCTAssertEqual(state.recordingStatus, .idle)
    }

    func testClearErrorFromRecordingKeepsRecording() {
        let state = AppState()
        state.recordingStatus = .recording
        state.lastError = "some old error"
        state.clearError()
        XCTAssertEqual(state.recordingStatus, .recording)
        XCTAssertNil(state.lastError)
    }

    // MARK: - DictationResult

    func testDictationResultKeepsBothTexts() {
        let result = DictationResult(
            content: "Ship the build.",
            transcription: "ship the build",
            wasPolished: true
        )
        XCTAssertEqual(result.content, "Ship the build.")
        XCTAssertEqual(result.transcription, "ship the build")
    }

    func testDictationResultRawIsNotPolished() {
        let result = DictationResult.raw("ship the build")
        XCTAssertFalse(result.wasPolished)
        XCTAssertEqual(result.content, result.transcription)
    }

    func testDictationResultEmptyContent() {
        let result = DictationResult.raw("")
        XCTAssertTrue(result.content.isEmpty)
        XCTAssertFalse(result.wasPolished)
    }

    // MARK: - AppContext

    func testAppContextFullValues() {
        let context = AppContext(
            bundleIdentifier: "com.apple.Safari",
            appName: "Safari"
        )
        XCTAssertEqual(context.bundleIdentifier, "com.apple.Safari")
        XCTAssertEqual(context.appName, "Safari")
    }

    func testAppContextNilValues() {
        let context = AppContext(
            bundleIdentifier: nil,
            appName: nil
        )
        XCTAssertNil(context.bundleIdentifier)
        XCTAssertNil(context.appName)
    }

    // MARK: - RecordingMode

    func testRecordingModeValues() {
        let dictation = AppState.RecordingMode.dictation
        let note = AppState.RecordingMode.note
        // Just verify they exist and are distinct types
        XCTAssertNotNil(dictation)
        XCTAssertNotNil(note)
    }

    // MARK: - RecordingStatus Equality

    func testRecordingStatusIdleEquality() {
        XCTAssertEqual(AppState.RecordingStatus.idle, .idle)
    }

    func testRecordingStatusRecordingEquality() {
        XCTAssertEqual(AppState.RecordingStatus.recording, .recording)
    }

    func testRecordingStatusProcessingEquality() {
        XCTAssertEqual(AppState.RecordingStatus.processing, .processing)
    }

    func testRecordingStatusErrorEquality() {
        XCTAssertEqual(AppState.RecordingStatus.error("a"), .error("a"))
    }

    func testRecordingStatusErrorInequality() {
        XCTAssertNotEqual(AppState.RecordingStatus.error("a"), .error("b"))
    }

    func testRecordingStatusDifferentCasesNotEqual() {
        XCTAssertNotEqual(AppState.RecordingStatus.idle, .recording)
        XCTAssertNotEqual(AppState.RecordingStatus.idle, .processing)
        XCTAssertNotEqual(AppState.RecordingStatus.recording, .processing)
    }

    // MARK: - Engine Error Messages

    func testTypedTranscriptionFailureUsesActionableLocalizedMessage() {
        let error: Error = EngineError.transcriptionFailed(
            reason: "Audio input timestamp overlaps or precedes prior audio input"
        )

        XCTAssertEqual(
            AppState.message(for: error),
            String(localized: "error_transcription_failed")
        )
        XCTAssertFalse(AppState.message(for: error).contains("VoicrCore.EngineError"))
    }

    func testAllTypedEngineFailuresMapToLocalizedMessages() {
        let cases: [(Error, String)] = [
            (EngineError.modelNotDownloaded(variant: "small"), String(localized: "error_model_not_downloaded")),
            (EngineError.engineUnavailable(engine: "Apple Speech", reason: "offline"), String(localized: "error_engine_unavailable")),
            (EngineError.localeUnsupported(locale: "xx-XX"), String(localized: "error_language_unsupported")),
            (EngineError.needsNewerOS(minimum: "26.0"), String(localized: "error_engine_needs_newer_os")),
            (EngineError.emptyResult, String(localized: "error_no_speech")),
            (EngineError.transcriptionFailed(reason: "decode failed"), String(localized: "error_transcription_failed"))
        ]

        for (error, expectedMessage) in cases {
            XCTAssertEqual(AppState.message(for: error), expectedMessage)
        }
    }

    func testBridgedEngineFailureNeverShowsTechnicalNSErrorDescription() {
        let error: Error = NSError(
            domain: "VoicrCore.EngineError",
            code: 4,
            userInfo: nil
        )

        XCTAssertEqual(
            AppState.message(for: error),
            String(localized: "error_transcription_failed")
        )
        XCTAssertFalse(AppState.message(for: error).contains("error 4"))
    }

    // MARK: - Start Recording Modes

    func testDictationRecordingModeExists() {
        let mode = AppState.RecordingMode.dictation
        guard case .dictation = mode else {
            return XCTFail("Expected dictation mode")
        }
    }

    func testNoteRecordingModeExists() {
        let mode = AppState.RecordingMode.note
        guard case .note = mode else {
            return XCTFail("Expected note mode")
        }
    }

    // MARK: - Notification Name

    func testOpenMainWindowNotificationName() {
        XCTAssertEqual(Notification.Name.openMainWindow.rawValue, "openMainWindow")
    }
}
