import Foundation
import Combine
import SwiftData

/// Drives the onboarding wizard: which step is showing, which are done, and what
/// "finished" means.
@MainActor
final class OnboardingModel: ObservableObject {
    @Published private(set) var step: OnboardingStep = .welcome

    /// Steps the user has completed, so the progress bar and back-navigation know
    /// where they've been.
    @Published private(set) var completed: Set<OnboardingStep> = []

    /// Flips when onboarding finishes. `RootView` watches it and sets
    /// `AppState.isOnboarded`, which swaps the window's content to the app.
    @Published var isFinished = false

    private let modelContext: ModelContext?

    init(modelContext: ModelContext? = nil) {
        self.modelContext = modelContext
    }

    // MARK: - Navigation

    func advance() {
        completed.insert(step)
        guard let next = nextVisibleStep(after: step) else {
            finish()
            return
        }
        step = next
    }

    func goBack() {
        guard let previous = previousVisibleStep(before: step) else { return }
        step = previous
    }

    /// Skips the current step without marking it complete — the AI step's
    /// "Skip for now". Selecting no AI must also deactivate any vendor that may
    /// have been configured earlier in this onboarding run. Its saved fields and
    /// credentials remain available if the user chooses it again in Settings.
    func skip() {
        skip(aiSettings: .shared)
    }

    func skip(aiSettings: AISettings) {
        guard step.isSkippable else { return }
        aiSettings.vendor = nil
        guard let next = nextVisibleStep(after: step) else {
            finish()
            return
        }
        step = next
    }

    // MARK: - Conditional steps

    /// Whether a step has nothing to show and should be passed over.
    ///
    /// Only `.language` is conditional: with an English-only Whisper model the
    /// engine accepts exactly one language, so a picker would be a screen with a
    /// single option and no decision to make.
    func shouldSkip(_ step: OnboardingStep) -> Bool {
        guard step == .language else { return false }
        return !EngineSettings.shared.shouldShowLanguagePicker
    }

    private func nextVisibleStep(after step: OnboardingStep) -> OnboardingStep? {
        var candidate = step.next
        while let current = candidate, shouldSkip(current) {
            candidate = current.next
        }
        return candidate
    }

    private func previousVisibleStep(before step: OnboardingStep) -> OnboardingStep? {
        var candidate = step.previous
        while let current = candidate, shouldSkip(current) {
            candidate = current.previous
        }
        return candidate
    }

    // MARK: - Completion

    /// Marks onboarding complete and lets the window close.
    ///
    /// Persisted in `AppSettings.onboardingCompleted` — the flag existed in 2.x and
    /// was never written, since 2.x had no onboarding at all.
    func finish() {
        completed.insert(step)
        if let modelContext {
            let settings = AppSettings.resolve(in: modelContext)
            settings.onboardingCompleted = true
            do {
                try modelContext.save()
            } catch {
                Log.app.error("OnboardingModel.finish: failed to persist completion - \(error)")
            }
        }
        isFinished = true
    }
}
