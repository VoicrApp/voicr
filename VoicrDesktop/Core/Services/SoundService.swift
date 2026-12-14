import AppKit

/// Service for playing sound feedback during recording workflow
class SoundService {
    static let shared = SoundService()

    private init() {}

    /// Play sound when recording starts
    func playStartRecording() {
        NSSound(named: "Tink")?.play()
    }

    /// Play sound when recording stops
    func playStopRecording() {
        NSSound(named: "Pop")?.play()
    }

    /// Play sound when processing is complete (with delay for toast animation)
    func playComplete(delay: TimeInterval = 0.3) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            NSSound(named: "Glass")?.play()
        }
    }

    /// Play sound for errors
    func playError() {
        NSSound(named: "Basso")?.play()
    }
}
