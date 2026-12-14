import XCTest
import VoicrIntelligence
@testable import Voicr_Desktop

@MainActor
final class OnboardingStepTests: XCTestCase {

    func testSevenStepsInOrder() {
        XCTAssertEqual(OnboardingStep.allCases, [
            .welcome, .howItWorks, .microphone, .accessibility,
            .transcription, .language, .aiEngine,
        ])
        XCTAssertEqual(OnboardingStep.count, 7)
    }

    /// The progress bar is 1-based; an off-by-one here would light the wrong marker.
    func testNumbersAreOneBased() {
        XCTAssertEqual(OnboardingStep.welcome.number, 1)
        XCTAssertEqual(OnboardingStep.aiEngine.number, 7)
    }

    func testOnlyTheAIStepIsSkippable() {
        for step in OnboardingStep.allCases {
            XCTAssertEqual(step.isSkippable, step == .aiEngine, "\(step)")
        }
    }

    func testNavigationEndsAtTheLastStep() {
        XCTAssertEqual(OnboardingStep.welcome.next, .howItWorks)
        XCTAssertEqual(OnboardingStep.aiEngine.next, nil)
        XCTAssertEqual(OnboardingStep.welcome.previous, nil)
        XCTAssertEqual(OnboardingStep.howItWorks.previous, .welcome)
    }

    func testStepNumbersAreContiguous() {
        let numbers = OnboardingStep.allCases.map(\.number)
        XCTAssertEqual(numbers, Array(1...OnboardingStep.count))
    }

    // MARK: - Model navigation

    func testAdvanceWalksForwardAndMarksCompletion() {
        let model = OnboardingModel()
        XCTAssertEqual(model.step, .welcome)

        model.advance()
        XCTAssertEqual(model.step, .howItWorks)
        XCTAssertTrue(model.completed.contains(.welcome))
        XCTAssertFalse(model.isFinished)
    }

    /// Language is conditional: with a single available language there is nothing to
    /// choose, so advancing past Transcription must land on the AI step instead.
    func testLanguageStepIsSkippedWhenOnlyOneLanguageIsAvailable() {
        let model = OnboardingModel()
        let skipsLanguage = model.shouldSkip(.language)
        // Mirrors whatever the engine currently reports, so the test holds on any
        // machine — what matters is that navigation agrees with `shouldSkip`.
        while model.step != .transcription { model.advance() }
        model.advance()
        XCTAssertEqual(model.step, skipsLanguage ? .aiEngine : .language)
    }

    func testOnlyLanguageIsEverConditional() {
        let model = OnboardingModel()
        for step in OnboardingStep.allCases where step != .language {
            XCTAssertFalse(model.shouldSkip(step), "\(step) must not be conditional")
        }
    }


    func testFinishMarksFinishedWithoutAContext() {
        // No ModelContext — finish must still complete rather than trapping.
        let model = OnboardingModel()
        model.finish()
        XCTAssertTrue(model.isFinished)
    }

    func testSkippingAIEndsOnboardingAndClearsTheActiveVendor() {
        let suiteName = "voicr.tests.onboarding.no-ai.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let aiSettings = AISettings(defaults: defaults)
        aiSettings.vendor = .ollama
        let model = OnboardingModel()
        while model.step != .aiEngine { model.advance() }

        model.skip(aiSettings: aiSettings)

        XCTAssertTrue(model.isFinished)
        XCTAssertNil(aiSettings.vendor)
        XCTAssertNil(defaults.string(forKey: "voicr.ai.vendor"))
    }

    func testOnlyCancellationOfTheOwningDownloadTaskIsSilent() {
        XCTAssertEqual(
            ModelDownloadFailureDisposition.resolve(taskWasCancelled: true),
            .cancelledByUser
        )
        XCTAssertEqual(
            ModelDownloadFailureDisposition.resolve(taskWasCancelled: false),
            .failed,
            "A downloader-generated CancellationError must be shown as a retryable failure"
        )
    }
}
