import CoreAudio
import Foundation

/// Controls the system default output device volume.
///
/// Mutes the default output device when recording starts (saving the previous
/// value) and restores it when recording stops. Silently no-ops if the device
/// does not expose a settable volume (HDMI passthrough, some Bluetooth devices).
protocol VolumeController {
    /// Begins an ownership-scoped mute session. The returned token is the only
    /// token allowed to restore this session, so stale async work cannot unmute
    /// a newer recording.
    @MainActor @discardableResult
    func beginMutedSession(ifEnabled enabled: Bool) -> UUID?

    /// Ends a matching mute session and restores every output device encountered
    /// while it was active. A stale or unknown token is ignored.
    @MainActor func endMutedSession(_ sessionID: UUID)
}

/// Small CoreAudio seam that keeps mute-session behavior deterministic in tests
/// without changing the machine running the test suite's real speaker volume.
@MainActor
protocol AudioVolumeBackend: AnyObject {
    func defaultOutputDeviceID() -> AudioDeviceID?
    func readVolume(deviceID: AudioDeviceID, channel: UInt32) -> Float32?
    @discardableResult
    func setVolume(deviceID: AudioDeviceID, channel: UInt32, value: Float32) -> Bool
}

@MainActor
final class SystemVolumeController: VolumeController {
    static let shared = SystemVolumeController(
        backend: CoreAudioVolumeBackend(),
        muteMonitorInterval: .seconds(1)
    )

    enum SavedState: Equatable {
        case master(deviceID: AudioDeviceID, value: Float32)
        case channels(deviceID: AudioDeviceID, values: [UInt32: Float32])

        var deviceID: AudioDeviceID {
            switch self {
            case .master(let deviceID, _), .channels(let deviceID, _):
                return deviceID
            }
        }
    }

    private(set) var saved: SavedState?
    private(set) var activeSessionID: UUID?
    private var savedByDevice: [AudioDeviceID: SavedState] = [:]
    private var unavailableDeviceIDsLogged: Set<AudioDeviceID> = []
    private var muteMonitorTask: Task<Void, Never>?
    private let backend: any AudioVolumeBackend
    private let muteMonitorInterval: Duration

    init(
        backend: any AudioVolumeBackend,
        muteMonitorInterval: Duration = .seconds(1)
    ) {
        self.backend = backend
        self.muteMonitorInterval = muteMonitorInterval
    }

    @discardableResult
    func beginMutedSession(ifEnabled enabled: Bool) -> UUID? {
        guard enabled else { return nil }

        // AppState permits only one recording. If key-repeat or another caller
        // reaches this method twice, retain the original owner and saved volume.
        if let activeSessionID {
            Log.recording.debug(
                "SystemVolumeController: reusing active mute session \(activeSessionID.uuidString, privacy: .public)"
            )
            return activeSessionID
        }

        let sessionID = UUID()
        activeSessionID = sessionID
        saved = nil
        savedByDevice.removeAll()
        unavailableDeviceIDsLogged.removeAll()
        muteCurrentOutput(for: sessionID)
        startMuteMonitor(for: sessionID)
        Log.recording.debug(
            "SystemVolumeController: mute session started \(sessionID.uuidString, privacy: .public)"
        )
        return sessionID
    }

    func endMutedSession(_ sessionID: UUID) {
        guard activeSessionID == sessionID else {
            Log.recording.notice(
                "SystemVolumeController: ignored stale restore for session \(sessionID.uuidString, privacy: .public)"
            )
            return
        }

        activeSessionID = nil
        muteMonitorTask?.cancel()
        muteMonitorTask = nil

        let states = Array(savedByDevice.values)
        savedByDevice.removeAll()
        unavailableDeviceIDsLogged.removeAll()
        saved = nil
        for state in states {
            restore(state)
        }
        Log.recording.debug(
            "SystemVolumeController: mute session ended \(sessionID.uuidString, privacy: .public), restoredDevices=\(states.count, privacy: .public)"
        )
    }

    // Compatibility helpers retained for the focused controller tests and any
    // non-recording cleanup path. AppState uses ownership-scoped APIs above.
    func muteIfEnabled(_ enabled: Bool) {
        _ = beginMutedSession(ifEnabled: enabled)
    }

    func restore() {
        guard let activeSessionID else { return }
        endMutedSession(activeSessionID)
    }

    /// Reasserts mute for the current route throughout an arbitrarily long
    /// recording. One CoreAudio read per second is negligible, avoids idle work,
    /// and covers both route changes and external volume changes.
    private func startMuteMonitor(for sessionID: UUID) {
        muteMonitorTask?.cancel()
        let interval = muteMonitorInterval
        muteMonitorTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: interval)
                } catch {
                    return
                }
                guard let self, self.activeSessionID == sessionID else { return }
                self.muteCurrentOutput(for: sessionID)
            }
        }
    }

    private func muteCurrentOutput(for sessionID: UUID) {
        guard activeSessionID == sessionID else { return }
        guard let deviceID = backend.defaultOutputDeviceID() else {
            Log.recording.debug("SystemVolumeController: no default output device during mute session")
            return
        }

        if let existing = savedByDevice[deviceID] {
            reassertMute(existing)
            return
        }

        if let master = backend.readVolume(deviceID: deviceID, channel: 0),
           backend.setVolume(deviceID: deviceID, channel: 0, value: 0) {
            unavailableDeviceIDsLogged.remove(deviceID)
            track(.master(deviceID: deviceID, value: master))
            Log.recording.debug(
                "SystemVolumeController: muted device \(deviceID, privacy: .public) (saved master=\(master))"
            )
            return
        }

        let channels = readChannelVolumes(deviceID: deviceID)
        guard !channels.isEmpty else {
            if unavailableDeviceIDsLogged.insert(deviceID).inserted {
                Log.recording.debug(
                    "SystemVolumeController: device \(deviceID, privacy: .public) has no settable volume"
                )
            }
            return
        }
        var didSetAny = false
        for channel in channels.keys {
            if backend.setVolume(deviceID: deviceID, channel: channel, value: 0) {
                didSetAny = true
            }
        }
        if didSetAny {
            unavailableDeviceIDsLogged.remove(deviceID)
            track(.channels(deviceID: deviceID, values: channels))
            Log.recording.debug(
                "SystemVolumeController: muted device \(deviceID, privacy: .public) per-channel (\(channels.count) channels)"
            )
        }
    }

    private func track(_ state: SavedState) {
        savedByDevice[state.deviceID] = state
        if saved == nil { saved = state }
    }

    private func reassertMute(_ state: SavedState) {
        switch state {
        case .master(let deviceID, _):
            guard let current = backend.readVolume(deviceID: deviceID, channel: 0),
                  current > 0.0001 else { return }
            _ = backend.setVolume(deviceID: deviceID, channel: 0, value: 0)
            Log.recording.notice(
                "SystemVolumeController: re-muted active recording after master-volume drift on device \(deviceID, privacy: .public)"
            )
        case .channels(let deviceID, let values):
            var drifted = false
            for channel in values.keys {
                guard let current = backend.readVolume(deviceID: deviceID, channel: channel),
                      current > 0.0001 else { continue }
                drifted = backend.setVolume(
                    deviceID: deviceID,
                    channel: channel,
                    value: 0
                ) || drifted
            }
            if drifted {
                Log.recording.notice(
                    "SystemVolumeController: re-muted active recording after channel-volume drift on device \(deviceID, privacy: .public)"
                )
            }
        }
    }

    private func restore(_ state: SavedState) {
        switch state {
        case .master(let deviceID, let value):
            _ = backend.setVolume(deviceID: deviceID, channel: 0, value: value)
            Log.recording.debug(
                "SystemVolumeController: restored device \(deviceID, privacy: .public) master to \(value)"
            )
        case .channels(let deviceID, let map):
            for (channel, value) in map {
                _ = backend.setVolume(deviceID: deviceID, channel: channel, value: value)
            }
            Log.recording.debug(
                "SystemVolumeController: restored device \(deviceID, privacy: .public) (\(map.count) channels)"
            )
        }
    }

    private func readChannelVolumes(deviceID: AudioDeviceID) -> [UInt32: Float32] {
        var result: [UInt32: Float32] = [:]
        for channel: UInt32 in [1, 2] {
            if let volume = backend.readVolume(deviceID: deviceID, channel: channel) {
                result[channel] = volume
            }
        }
        return result
    }
}

@MainActor
private final class CoreAudioVolumeBackend: AudioVolumeBackend {
    func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address, 0, nil, &size, &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    func readVolume(deviceID: AudioDeviceID, channel: UInt32) -> Float32? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: channel
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr,
              settable.boolValue else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value)
        guard status == noErr else { return nil }
        return value
    }

    @discardableResult
    func setVolume(deviceID: AudioDeviceID, channel: UInt32, value: Float32) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: channel
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr,
              settable.boolValue else { return false }
        var clamped = max(0, min(1, value))
        let size = UInt32(MemoryLayout<Float32>.size)
        let status = AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &clamped)
        return status == noErr
    }
}
