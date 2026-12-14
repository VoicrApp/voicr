import XCTest
@testable import Voicr_Desktop

final class SoundServiceTests: XCTestCase {

    // MARK: - Singleton

    func testSharedInstanceExists() {
        XCTAssertNotNil(SoundService.shared)
    }

    func testSharedInstanceIsSame() {
        let a = SoundService.shared
        let b = SoundService.shared
        XCTAssertTrue(a === b)
    }

    // MARK: - Methods Exist (smoke tests)

    func testPlayStartRecordingDoesNotCrash() {
        // Just verify the method can be called without crashing
        SoundService.shared.playStartRecording()
    }

    func testPlayStopRecordingDoesNotCrash() {
        SoundService.shared.playStopRecording()
    }

    func testPlayCompleteDoesNotCrash() {
        SoundService.shared.playComplete()
    }

    func testPlayCompleteWithCustomDelay() {
        SoundService.shared.playComplete(delay: 0)
    }

    func testPlayErrorDoesNotCrash() {
        SoundService.shared.playError()
    }
}
