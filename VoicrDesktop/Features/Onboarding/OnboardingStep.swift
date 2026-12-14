import Foundation

/// The seven setup steps, in order.
///
/// Two screens in the design are *conditional branches* rather than steps of their
/// own, and both are rendered inside the step they belong to: the Whisper model
/// download lives in `.transcription`, and the cloud credential fields live in
/// `.aiEngine`. They share their parent's progress marker.
///
/// `.language` is skipped outright when the chosen engine offers only one language
/// (an English-only Whisper model) — there is nothing to choose. See
/// `OnboardingModel.shouldSkip`.
///
/// There is deliberately no "you're all set" step. It was the only screen with no
/// decision on it, and everything it said lives somewhere the user sees more than
/// once: the Status tab shows the FN keycap and readiness on every launch, and the
/// no-AI-engine notice belongs there as a persistent banner rather than a sentence
/// dismissed during setup.
enum OnboardingStep: Int, CaseIterable, Identifiable, Hashable {
    case welcome
    case howItWorks
    case microphone
    case accessibility
    case transcription
    case language
    case aiEngine

    var id: Int { rawValue }

    /// 1-based position, for the progress bar.
    var number: Int { rawValue + 1 }

    static var count: Int { allCases.count }

    /// Whether the user may move past this step without satisfying it. Voicr is
    /// fully usable without an AI engine — raw dictation, notes, snippets and
    /// history all work — so that one step alone is skippable.
    var isSkippable: Bool {
        self == .aiEngine
    }

    var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }
}
