import XCTest
@testable import Voicr_Desktop

final class RecordingServiceExtendedTests: XCTestCase {

    // MARK: - isRecording

    func testIsRecordingInitiallyFalse() async {
        let service = RecordingService()
        let recording = await service.isRecording
        XCTAssertFalse(recording)
    }

    // MARK: - getRecordingDuration

    func testGetRecordingDurationInitiallyZero() async {
        let service = RecordingService()
        let duration = await service.getRecordingDuration()
        XCTAssertEqual(duration, 0)
    }

    // MARK: - getCurrentAmplitude

    func testGetCurrentAmplitudeInitiallyZero() async {
        let service = RecordingService()
        let amplitude = await service.getCurrentAmplitude()
        XCTAssertEqual(amplitude, 0)
    }

    // MARK: - hasMicrophonePermission

    func testHasMicrophonePermissionReturnsBoolean() async {
        let service = RecordingService()
        let _ = await service.hasMicrophonePermission()
    }

    // MARK: - Cancel Without Recording

    func testCancelWithoutRecordingIsSafe() async {
        let service = RecordingService()
        await service.cancelRecording()
        let recording = await service.isRecording
        XCTAssertFalse(recording)
    }

    // MARK: - Stop Without Recording Throws

    func testStopWithoutRecordingThrows() async {
        let service = RecordingService()
        do {
            _ = try await service.stopRecording()
            XCTFail("Expected error")
        } catch let error as RecordingService.RecordingError {
            XCTAssertEqual(error.errorDescription, "No recording in progress.")
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    // MARK: - RecordingError Equality

    func testRecordingErrorMicrophoneDenied() {
        let error = RecordingService.RecordingError.microphonePermissionDenied
        XCTAssertTrue(error.errorDescription!.contains("Microphone"))
    }

    func testRecordingErrorInProgress() {
        let error = RecordingService.RecordingError.recordingInProgress
        XCTAssertTrue(error.errorDescription!.contains("already in progress"))
    }

    func testRecordingErrorNoRecording() {
        let error = RecordingService.RecordingError.noRecordingInProgress
        XCTAssertTrue(error.errorDescription!.contains("No recording"))
    }

    func testRecordingErrorFailed() {
        let error = RecordingService.RecordingError.recordingFailed("codec error")
        XCTAssertTrue(error.errorDescription!.contains("codec error"))
    }

    func testRecordingErrorFileNotFound() {
        let error = RecordingService.RecordingError.fileNotFound
        XCTAssertTrue(error.errorDescription!.contains("not found"))
    }

}
