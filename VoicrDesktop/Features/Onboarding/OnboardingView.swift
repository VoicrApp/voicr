import SwiftUI
import SwiftData

/// The onboarding wizard: progress markers across the top, current step below.
struct OnboardingView: View {
    @ObservedObject var model: OnboardingModel

    var body: some View {
        // Margins are the design's: the progress track spans x 64…756, content sits
        // at x 56, headings start at y 74, and the footer's baseline is 30 up from the
        // bottom. Everything below is derived from those four numbers.
        VStack(spacing: 0) {
            OnboardingProgressBar(
                total: OnboardingStep.count,
                current: model.step.number
            )
            .padding(.horizontal, 64)
            .padding(.top, 23)
            .padding(.bottom, 35)

            VStack(alignment: .leading, spacing: 0) {
                step
            }
            .padding(.horizontal, 56)
            .padding(.bottom, 30)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        // Exactly the setup content area, and exactly the size `RootView` gives the
        // window — the two must agree. When the view was narrower than the window, the
        // leftover strip of bare window read as a stray vertical line; when its height
        // was unbounded, `windowResizability(.contentMinSize)` refused to let the
        // window shrink to its fixed height at all. No background, so the window's
        // colour shows.
        .frame(width: 984, height: 665, alignment: .top)
    }

    @ViewBuilder
    private var step: some View {
        switch model.step {
        case .welcome:
            WelcomeStep(model: model)
        case .howItWorks:
            HowItWorksStep(model: model)
        case .microphone:
            MicrophoneStep(model: model)
        case .accessibility:
            AccessibilityStep(model: model)
        case .transcription:
            TranscriptionStep(model: model)
        case .language:
            LanguageStep(model: model)
        case .aiEngine:
            AIEngineStep(model: model)
        }
    }
}
