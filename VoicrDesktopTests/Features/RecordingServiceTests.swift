import XCTest
@testable import Voicr_Desktop

final class RecordingServiceTests: XCTestCase {

    // MARK: - Temporary file ownership

    func testTemporaryRecordingURLsAreUniqueAndManaged() {
        let urls = Set((0..<100).map { _ in TemporaryRecordingFiles.makeURL() })
        XCTAssertEqual(urls.count, 100)
        XCTAssertTrue(urls.allSatisfy(TemporaryRecordingFiles.isManaged))
    }

    func testTemporaryRecordingLeaseDeletesFileAndIsIdempotent() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("voicr-cleanup-test-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let url = TemporaryRecordingFiles.makeURL(in: directory)
        XCTAssertTrue(FileManager.default.createFile(atPath: url.path, contents: Data("audio".utf8)))
        let lease = TemporaryRecordingLease(url: url)

        XCTAssertTrue(lease.discard())
        XCTAssertTrue(lease.discard())
        XCTAssertTrue(lease.isDiscarded)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testAbandonedCleanupRemovesOnlyManagedRegularFiles() throws {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("voicr-abandoned-test-\(UUID())", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: directory) }

        let first = TemporaryRecordingFiles.makeURL(in: directory)
        let second = TemporaryRecordingFiles.makeURL(in: directory)
        let unrelatedM4A = directory.appendingPathComponent("other_recording.m4a")
        let similarText = directory.appendingPathComponent("voicr_recording_notes.txt")
        for url in [first, second, unrelatedM4A, similarText] {
            XCTAssertTrue(fileManager.createFile(atPath: url.path, contents: Data("test".utf8)))
        }

        XCTAssertEqual(
            TemporaryRecordingFiles.discardAbandoned(
                in: directory,
                fileManager: fileManager
            ),
            2
        )
        XCTAssertFalse(fileManager.fileExists(atPath: first.path))
        XCTAssertFalse(fileManager.fileExists(atPath: second.path))
        XCTAssertTrue(fileManager.fileExists(atPath: unrelatedM4A.path))
        XCTAssertTrue(fileManager.fileExists(atPath: similarText.path))
    }

    // MARK: - RecordingError

    func testMicrophonePermissionDeniedDescription() {
        let error = RecordingService.RecordingError.microphonePermissionDenied
        XCTAssertTrue(error.errorDescription?.contains("Microphone permission denied") ?? false)
    }

    func testRecordingInProgressDescription() {
        let error = RecordingService.RecordingError.recordingInProgress
        XCTAssertEqual(error.errorDescription, "Recording is already in progress.")
    }

    func testNoRecordingInProgressDescription() {
        let error = RecordingService.RecordingError.noRecordingInProgress
        XCTAssertEqual(error.errorDescription, "No recording in progress.")
    }

    func testRecordingFailedDescription() {
        let error = RecordingService.RecordingError.recordingFailed("Codec error")
        XCTAssertEqual(error.errorDescription, "Recording failed: Codec error")
    }

    func testFileNotFoundDescription() {
        let error = RecordingService.RecordingError.fileNotFound
        XCTAssertEqual(error.errorDescription, "Recording file not found.")
    }

    // MARK: - Initial State

    func testInitialStateNotRecording() async {
        let service = RecordingService()
        let isRecording = await service.isRecording
        XCTAssertFalse(isRecording)
    }

    func testInitialDurationZero() async {
        let service = RecordingService()
        let duration = await service.getRecordingDuration()
        XCTAssertEqual(duration, 0)
    }

    func testInitialAmplitudeZero() async {
        let service = RecordingService()
        let amplitude = await service.getCurrentAmplitude()
        XCTAssertEqual(amplitude, 0)
    }

    // MARK: - Stop Without Start

    func testStopWithoutStartThrows() async {
        let service = RecordingService()
        do {
            _ = try await service.stopRecording()
            XCTFail("Should have thrown noRecordingInProgress")
        } catch let error as RecordingService.RecordingError {
            if case .noRecordingInProgress = error {} else {
                XCTFail("Wrong error type: \(error)")
            }
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }

    // MARK: - Cancel Without Start

    func testCancelWithoutStartDoesNotCrash() async {
        let service = RecordingService()
        await service.cancelRecording()
        // Should not crash
        let isRecording = await service.isRecording
        XCTAssertFalse(isRecording)
    }

}
