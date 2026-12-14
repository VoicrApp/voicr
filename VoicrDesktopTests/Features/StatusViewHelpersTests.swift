import XCTest
import SwiftUI
@testable import Voicr_Desktop

@MainActor
final class StatusViewHelpersTests: XCTestCase {

    // MARK: - usageBarColor

    func testUsageBarColorLowUsage() {
        let color = StatusViewHelpers.usageBarColor(percentage: 0.3)
        XCTAssertEqual(color, .blue)
    }

    func testUsageBarColorMediumUsage() {
        let color = StatusViewHelpers.usageBarColor(percentage: 0.5)
        XCTAssertEqual(color, .blue)
    }

    func testUsageBarColorAt70Percent() {
        let color = StatusViewHelpers.usageBarColor(percentage: 0.7)
        XCTAssertEqual(color, .orange)
    }

    func testUsageBarColorAt80Percent() {
        let color = StatusViewHelpers.usageBarColor(percentage: 0.8)
        XCTAssertEqual(color, .orange)
    }

    func testUsageBarColorAt90Percent() {
        let color = StatusViewHelpers.usageBarColor(percentage: 0.9)
        XCTAssertEqual(color, .red)
    }

    func testUsageBarColorAt100Percent() {
        let color = StatusViewHelpers.usageBarColor(percentage: 1.0)
        XCTAssertEqual(color, .red)
    }

    func testUsageBarColorAtZero() {
        let color = StatusViewHelpers.usageBarColor(percentage: 0.0)
        XCTAssertEqual(color, .blue)
    }

    func testUsageBarColorCustomAccent() {
        let color = StatusViewHelpers.usageBarColor(percentage: 0.3, accentColor: .green)
        XCTAssertEqual(color, .green)
    }

    func testUsageBarColorJustBelow70() {
        let color = StatusViewHelpers.usageBarColor(percentage: 0.69)
        XCTAssertEqual(color, .blue)
    }

    func testUsageBarColorJustBelow90() {
        let color = StatusViewHelpers.usageBarColor(percentage: 0.89)
        XCTAssertEqual(color, .orange)
    }

    // MARK: - keycapBorderColor

    func testBorderColorIdleWithPermissions() {
        let color = StatusViewHelpers.keycapBorderColor(
            recordingStatus: .idle,
            microphoneGranted: true
        )
        XCTAssertEqual(color, .green)
    }

    func testBorderColorIdleWithoutPermissions() {
        let color = StatusViewHelpers.keycapBorderColor(
            recordingStatus: .idle,
            microphoneGranted: false
        )
        XCTAssertEqual(color, .orange)
    }

    func testBorderColorRecording() {
        let color = StatusViewHelpers.keycapBorderColor(
            recordingStatus: .recording,
            microphoneGranted: true
        )
        XCTAssertEqual(color, .blue)
    }

    func testBorderColorProcessing() {
        let color = StatusViewHelpers.keycapBorderColor(
            recordingStatus: .processing,
            microphoneGranted: true
        )
        XCTAssertEqual(color, .blue)
    }

    func testBorderColorError() {
        let color = StatusViewHelpers.keycapBorderColor(
            recordingStatus: .error("test"),
            microphoneGranted: true
        )
        XCTAssertEqual(color, .red)
    }

    func testBorderColorFailedModelIsRedInsteadOfReadyGreen() {
        let color = StatusViewHelpers.keycapBorderColor(
            recordingStatus: .idle,
            microphoneGranted: true,
            enginePreparationState: .failed(modelName: "Whisper Small")
        )
        XCTAssertEqual(color, .red)
    }

    func testBorderColorCustomAccent() {
        let color = StatusViewHelpers.keycapBorderColor(
            recordingStatus: .recording,
            microphoneGranted: true,
            accentColor: .purple
        )
        XCTAssertEqual(color, .purple)
    }

    // MARK: - keycapContentColor

    func testContentColorIdle() {
        let color = StatusViewHelpers.keycapContentColor(recordingStatus: .idle)
        XCTAssertEqual(color, .primary)
    }

    func testContentColorRecording() {
        let color = StatusViewHelpers.keycapContentColor(recordingStatus: .recording)
        XCTAssertEqual(color, .blue)
    }

    func testContentColorProcessing() {
        let color = StatusViewHelpers.keycapContentColor(recordingStatus: .processing)
        XCTAssertEqual(color, .blue)
    }

    func testContentColorError() {
        let color = StatusViewHelpers.keycapContentColor(recordingStatus: .error("err"))
        XCTAssertEqual(color, .red)
    }

    func testContentColorFailedModelIsRed() {
        let color = StatusViewHelpers.keycapContentColor(
            recordingStatus: .idle,
            enginePreparationState: .failed(modelName: "Whisper Small")
        )
        XCTAssertEqual(color, .red)
    }

    func testContentColorCustomAccent() {
        let color = StatusViewHelpers.keycapContentColor(
            recordingStatus: .recording,
            accentColor: .purple
        )
        XCTAssertEqual(color, .purple)
    }

    // MARK: - keycapGlowColor

    func testGlowColorIdle() {
        let color = StatusViewHelpers.keycapGlowColor(recordingStatus: .idle)
        XCTAssertEqual(color, .clear)
    }

    func testGlowColorRecording() {
        let color = StatusViewHelpers.keycapGlowColor(recordingStatus: .recording)
        XCTAssertEqual(color, .blue)
    }

    func testGlowColorProcessing() {
        let color = StatusViewHelpers.keycapGlowColor(recordingStatus: .processing)
        XCTAssertEqual(color, .blue)
    }

    func testGlowColorError() {
        let color = StatusViewHelpers.keycapGlowColor(recordingStatus: .error("err"))
        XCTAssertEqual(color, .red)
    }

    func testGlowColorFailedModelIsRed() {
        let color = StatusViewHelpers.keycapGlowColor(
            recordingStatus: .idle,
            enginePreparationState: .failed(modelName: "Whisper Small")
        )
        XCTAssertEqual(color, .red)
    }

    func testGlowColorCustomAccent() {
        let color = StatusViewHelpers.keycapGlowColor(
            recordingStatus: .recording,
            accentColor: .purple
        )
        XCTAssertEqual(color, .purple)
    }

    // MARK: - statusText

    func testStatusTextIdleWithPermissions() {
        let text = StatusViewHelpers.statusText(
            recordingStatus: .idle,
            microphoneGranted: true
        )
        XCTAssertFalse(text.isEmpty)
    }

    func testStatusTextIdleWithoutPermissions() {
        let text = StatusViewHelpers.statusText(
            recordingStatus: .idle,
            microphoneGranted: false
        )
        XCTAssertFalse(text.isEmpty)
    }

    func testStatusTextIdlePermissionsChangesText() {
        let withPerms = StatusViewHelpers.statusText(recordingStatus: .idle, microphoneGranted: true)
        let withoutPerms = StatusViewHelpers.statusText(recordingStatus: .idle, microphoneGranted: false)
        XCTAssertNotEqual(withPerms, withoutPerms)
    }

    func testStatusTextRecording() {
        let text = StatusViewHelpers.statusText(
            recordingStatus: .recording,
            microphoneGranted: true
        )
        XCTAssertFalse(text.isEmpty)
    }

    func testStatusTextProcessing() {
        let text = StatusViewHelpers.statusText(
            recordingStatus: .processing,
            microphoneGranted: true
        )
        XCTAssertFalse(text.isEmpty)
    }

    func testStatusTextError() {
        let text = StatusViewHelpers.statusText(
            recordingStatus: .error("Custom error"),
            microphoneGranted: true
        )
        XCTAssertEqual(text, "Custom error")
    }

    func testStatusTextErrorPreservesMessage() {
        let errorMsg = "Microphone access denied"
        let text = StatusViewHelpers.statusText(
            recordingStatus: .error(errorMsg),
            microphoneGranted: false
        )
        XCTAssertEqual(text, errorMsg)
    }

    func testStatusTextFailedModelIsUnavailableInsteadOfReady() {
        let text = StatusViewHelpers.statusText(
            recordingStatus: .idle,
            microphoneGranted: true,
            enginePreparationState: .failed(modelName: "Whisper Small")
        )
        XCTAssertEqual(text, String(localized: "error_engine_unavailable"))
        XCTAssertNotEqual(text, String(localized: "status_ready"))
    }

    func testStatusTextFailedModelReplacesProcessing() {
        let text = StatusViewHelpers.statusText(
            recordingStatus: .processing,
            microphoneGranted: true,
            enginePreparationState: .failed(modelName: "Whisper Small")
        )
        XCTAssertEqual(text, String(localized: "error_engine_unavailable"))
    }

    func testExplicitRecordingErrorWinsOverFailedModel() {
        let text = StatusViewHelpers.statusText(
            recordingStatus: .error("Specific transcription error"),
            microphoneGranted: true,
            enginePreparationState: .failed(modelName: "Whisper Small")
        )
        XCTAssertEqual(text, "Specific transcription error")
    }
}
