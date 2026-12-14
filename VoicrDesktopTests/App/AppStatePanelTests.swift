import XCTest
@testable import Voicr_Desktop

@MainActor
private final class FakePanel: DictationPanelPresenting {
    var levelProvider: (@Sendable () async -> Float)?
    private(set) var states: [DictationPanelState] = []
    private(set) var dismissCount = 0
    var onDismiss: (() -> Void)?

    func update(_ state: DictationPanelState) { states.append(state) }
    func dismiss() {
        dismissCount += 1
        onDismiss?()
    }
}

@MainActor
final class AppStatePanelTests: XCTestCase {

    // MARK: - willPolish

    func testWillPolishWhenPromptEngineAndNotSkipped() {
        XCTAssertTrue(AppState.willPolish(prompt: "Fix grammar", skipPolishing: false, isEngineConfigured: true))
    }

    func testWillNotPolishWhenSkipped() {
        XCTAssertFalse(AppState.willPolish(prompt: "Fix grammar", skipPolishing: true, isEngineConfigured: true))
    }

    func testWillNotPolishWithEmptyPrompt() {
        XCTAssertFalse(AppState.willPolish(prompt: "", skipPolishing: false, isEngineConfigured: true))
    }

    func testWillNotPolishWithoutEngine() {
        XCTAssertFalse(AppState.willPolish(prompt: "Fix grammar", skipPolishing: false, isEngineConfigured: false))
    }

    // MARK: - Panel wiring

    func testDefaultPanelIsSharedToastManager() {
        let state = AppState()
        XCTAssertTrue(state.panel === ToastManager.shared)
    }

    func testSetErrorShowsErrorMessageInPanel() {
        let state = AppState()
        let panel = FakePanel()
        state.panel = panel

        state.setError("Microphone unavailable")

        XCTAssertEqual(panel.states, [.message("Microphone unavailable", isError: true)])
        XCTAssertEqual(state.recordingStatus, .error("Microphone unavailable"))
    }

    func testCancelRecordingDismissesPanel() async {
        let state = AppState()
        let panel = FakePanel()
        state.panel = panel
        let dismissed = expectation(description: "panel dismissed")
        panel.onDismiss = { dismissed.fulfill() }

        state.cancelRecording()

        await fulfillment(of: [dismissed], timeout: 2)
        XCTAssertEqual(panel.dismissCount, 1)
    }

    func testStartRecordingClearsStaleErrorInsteadOfIgnoringKey() {
        let state = AppState()
        state.panel = FakePanel()
        state.setError("x")

        state.startRecording()

        if case .error = state.recordingStatus {
            XCTFail("startRecording should clear a stale error before the idle guard")
        }
    }
}
