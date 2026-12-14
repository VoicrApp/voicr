import SwiftUI

/// Pure logic extracted from StatusView for testability
enum StatusViewHelpers {

    /// Determines the usage bar color based on usage percentage
    static func usageBarColor(percentage: Double, accentColor: Color = .blue) -> Color {
        if percentage >= 0.9 {
            return .red
        } else if percentage >= 0.7 {
            return .orange
        } else {
            return accentColor
        }
    }

    /// Determines the keycap border color based on recording status and permissions
    static func keycapBorderColor(
        recordingStatus: AppState.RecordingStatus,
        microphoneGranted: Bool,
        accessibilityGranted: Bool = true,
        enginePreparationState: EngineSettings.PreparationState = .idle,
        accentColor: Color = .blue
    ) -> Color {
        if preparationFailureIsVisible(
            recordingStatus: recordingStatus,
            enginePreparationState: enginePreparationState
        ) {
            return .red
        }
        switch recordingStatus {
        case .idle:
            return (microphoneGranted && accessibilityGranted) ? .green : .orange
        case .recording:
            return accentColor
        case .processing:
            return accentColor
        case .error:
            return .red
        }
    }

    /// Determines the keycap content color based on recording status
    static func keycapContentColor(
        recordingStatus: AppState.RecordingStatus,
        enginePreparationState: EngineSettings.PreparationState = .idle,
        accentColor: Color = .blue
    ) -> Color {
        if preparationFailureIsVisible(
            recordingStatus: recordingStatus,
            enginePreparationState: enginePreparationState
        ) {
            return .red
        }
        switch recordingStatus {
        case .idle:
            return .primary
        case .recording:
            return accentColor
        case .processing:
            return accentColor
        case .error:
            return .red
        }
    }

    /// Determines the keycap glow color based on recording status
    static func keycapGlowColor(
        recordingStatus: AppState.RecordingStatus,
        enginePreparationState: EngineSettings.PreparationState = .idle,
        accentColor: Color = .blue
    ) -> Color {
        if preparationFailureIsVisible(
            recordingStatus: recordingStatus,
            enginePreparationState: enginePreparationState
        ) {
            return .red
        }
        switch recordingStatus {
        case .idle:
            return .clear
        case .recording, .processing:
            return accentColor
        case .error:
            return .red
        }
    }

    /// Determines status text based on recording status and permissions
    static func statusText(
        recordingStatus: AppState.RecordingStatus,
        microphoneGranted: Bool,
        accessibilityGranted: Bool = true,
        enginePreparationState: EngineSettings.PreparationState = .idle
    ) -> String {
        if preparationFailureIsVisible(
            recordingStatus: recordingStatus,
            enginePreparationState: enginePreparationState
        ) {
            return String(localized: "error_engine_unavailable")
        }
        switch recordingStatus {
        case .idle:
            return (microphoneGranted && accessibilityGranted) ? String(localized: "status_ready") : String(localized: "setup_required")
        case .recording:
            return String(localized: "status_recording")
        case .processing:
            return String(localized: "status_processing")
        case .error(let msg):
            return msg
        }
    }

    /// Menu bar status text (simpler variant without permissions check)
    static func menuBarStatusText(
        recordingStatus: AppState.RecordingStatus,
        enginePreparationState: EngineSettings.PreparationState = .idle
    ) -> String {
        if preparationFailureIsVisible(
            recordingStatus: recordingStatus,
            enginePreparationState: enginePreparationState
        ) {
            return String(localized: "error_engine_unavailable")
        }
        switch recordingStatus {
        case .idle:
            return String(localized: "status_ready")
        case .recording:
            return String(localized: "status_recording")
        case .processing:
            return String(localized: "status_processing")
        case .error(let message):
            return message
        }
    }

    /// A recording already in progress and an explicit recording error remain
    /// higher-priority UI states. At idle or while waiting to process, however,
    /// a failed engine must never fall through to the green "Ready" state.
    private static func preparationFailureIsVisible(
        recordingStatus: AppState.RecordingStatus,
        enginePreparationState: EngineSettings.PreparationState
    ) -> Bool {
        guard enginePreparationState.failedModelName != nil else { return false }
        switch recordingStatus {
        case .idle, .processing:
            return true
        case .recording, .error:
            return false
        }
    }
}
