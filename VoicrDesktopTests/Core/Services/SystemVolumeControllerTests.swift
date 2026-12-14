import XCTest
import CoreAudio
@testable import Voicr_Desktop

@MainActor
final class SystemVolumeControllerTests: XCTestCase {

    private var backend: FakeAudioVolumeBackend!
    private var controller: SystemVolumeController!

    override func setUp() async throws {
        try await super.setUp()
        backend = FakeAudioVolumeBackend(masterVolumes: [1: 0.63])
        controller = SystemVolumeController(
            backend: backend,
            muteMonitorInterval: .milliseconds(20)
        )
    }

    override func tearDown() async throws {
        // Always close the synthetic session so monitor tasks cannot cross tests.
        controller.restore()
        controller = nil
        backend = nil
        try await super.tearDown()
    }

    // MARK: - Gating

    func testMuteWhenDisabledIsNoOp() {
        controller.muteIfEnabled(false)
        XCTAssertNil(controller.saved, "When the setting is OFF, no state should be saved")
    }

    func testRestoreWithoutMuteIsHarmless() {
        // No prior mute; restore should be a no-op and leave state untouched.
        controller.restore()
        XCTAssertNil(controller.saved)
    }

    // MARK: - Lifecycle

    func testMuteThenRestoreClearsSavedState() {
        controller.muteIfEnabled(true)
        XCTAssertEqual(backend.masterVolumes[1], 0)
        controller.restore()
        XCTAssertNil(controller.saved, "restore() must clear saved state")
        XCTAssertEqual(backend.masterVolumes[1], 0.63)
    }

    func testMuteIsIdempotent() {
        controller.muteIfEnabled(true)
        let firstSaved = controller.saved
        let firstSession = controller.activeSessionID
        controller.muteIfEnabled(true)
        XCTAssertEqual(controller.saved, firstSaved,
                       "Second mute must not overwrite the originally-saved value")
        XCTAssertEqual(controller.activeSessionID, firstSession,
                       "Second mute must retain the original session owner")
    }

    func testStaleSessionCannotRestoreActiveRecording() {
        let first = controller.beginMutedSession(ifEnabled: true)
        XCTAssertNotNil(first)
        controller.restore()

        let current = controller.beginMutedSession(ifEnabled: true)
        XCTAssertNotNil(current)
        XCTAssertNotEqual(first, current)

        controller.endMutedSession(first!)
        XCTAssertEqual(controller.activeSessionID, current,
                       "A stale stop task must not restore a newer recording")

        controller.endMutedSession(current!)
        XCTAssertNil(controller.activeSessionID)
    }

    func testMuteSessionHasNoDurationLimit() async throws {
        let sessionID = controller.beginMutedSession(ifEnabled: true)
        XCTAssertNotNil(sessionID)

        // Duration does not drive the lifecycle: only the matching terminal
        // event ends the mute, regardless of how long recording remains active.
        try await Task.sleep(for: .milliseconds(75))
        XCTAssertEqual(controller.activeSessionID, sessionID)

        controller.endMutedSession(sessionID!)
        XCTAssertNil(controller.activeSessionID)
    }

    func testMonitorReassertsMuteAfterExternalVolumeDrift() async throws {
        let sessionID = controller.beginMutedSession(ifEnabled: true)!
        XCTAssertEqual(backend.masterVolumes[1], 0)

        // Simulate macOS, a device driver, or a media key changing output while
        // the FN recording is still active.
        backend.masterVolumes[1] = 0.4
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(backend.masterVolumes[1], 0)
        controller.endMutedSession(sessionID)
        XCTAssertEqual(backend.masterVolumes[1], 0.63)
    }

    func testMonitorMutesAndRestoresAChangedOutputRoute() async throws {
        let sessionID = controller.beginMutedSession(ifEnabled: true)!
        backend.masterVolumes[2] = 0.42
        backend.defaultDeviceID = 2

        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(backend.masterVolumes[2], 0)

        controller.endMutedSession(sessionID)
        XCTAssertEqual(backend.masterVolumes[1], 0.63)
        XCTAssertEqual(backend.masterVolumes[2], 0.42)
    }
}

@MainActor
private final class FakeAudioVolumeBackend: AudioVolumeBackend {
    var defaultDeviceID: AudioDeviceID? = 1
    var masterVolumes: [AudioDeviceID: Float32]

    init(masterVolumes: [AudioDeviceID: Float32]) {
        self.masterVolumes = masterVolumes
    }

    func defaultOutputDeviceID() -> AudioDeviceID? {
        defaultDeviceID
    }

    func readVolume(deviceID: AudioDeviceID, channel: UInt32) -> Float32? {
        guard channel == 0 else { return nil }
        return masterVolumes[deviceID]
    }

    func setVolume(deviceID: AudioDeviceID, channel: UInt32, value: Float32) -> Bool {
        guard channel == 0, masterVolumes[deviceID] != nil else { return false }
        masterVolumes[deviceID] = value
        return true
    }
}
