import Foundation

/// What the dictation panel shows. One panel lives for the whole dictation and
/// moves through these states in place: listening → transcribing → polishing →
/// final, or a short message when there is nothing to show.
enum DictationPanelState: Equatable {
    /// FN held. `isNote` is true for FN + Control.
    case listening(isNote: Bool)
    /// FN released; on-device transcription is running.
    case transcribing
    /// The raw transcript is ready and the AI rewrite is running.
    case polishing(raw: String)
    /// The result was pasted or the note saved. Copy + Close are available.
    case final(ToastMode)
    /// A one-line status: "Didn't catch that" (`isError == false`) or an error.
    case message(String, isError: Bool)

    /// Seconds until the panel hides itself, or `nil` while work is in flight.
    var autoDismissDelay: TimeInterval? {
        switch self {
        case .listening, .transcribing, .polishing:
            return nil
        case .final:
            return 5
        case .message(_, let isError):
            return isError ? 3 : 1.5
        }
    }

    /// Only the final result takes mouse input. Earlier states must never
    /// intercept a click or become key, so the paste lands in the user's app.
    var isInteractive: Bool {
        if case .final = self { return true }
        return false
    }
}

/// The seam `AppState` drives. `ToastManager` is the real implementation;
/// tests substitute a recording fake.
@MainActor
protocol DictationPanelPresenting: AnyObject {
    /// Source for the listening waveform, read about every 50 ms. Linear 0…1.
    var levelProvider: (@Sendable () async -> Float)? { get set }
    func update(_ state: DictationPanelState)
    func dismiss()
}
