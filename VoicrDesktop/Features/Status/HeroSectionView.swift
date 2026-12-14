import SwiftUI

struct HeroSectionView: View {
    let recordingStatus: AppState.RecordingStatus
    let enginePreparationState: EngineSettings.PreparationState
    let microphoneGranted: Bool
    let accessibilityGranted: Bool

    private let accentColor = Color.blue

    private var allPermissionsGranted: Bool {
        microphoneGranted && accessibilityGranted
    }

    private var isRecordingActive: Bool {
        recordingStatus == .recording
    }

    private var isProcessing: Bool {
        recordingStatus == .processing
    }

    /// Recording remains the most important state while the key is held. Once
    /// the user releases it, model preparation replaces the vague "Processing"
    /// label until the runtime is genuinely ready to decode.
    private var isModelLoading: Bool {
        enginePreparationState.loadingModelName != nil && canShowEngineLifecycle
    }

    private var isModelFailed: Bool {
        enginePreparationState.failedModelName != nil && canShowEngineLifecycle
    }

    private var canShowEngineLifecycle: Bool {
        switch recordingStatus {
        case .idle, .processing:
            return true
        case .recording, .error:
            return false
        }
    }

    private var statusText: String {
        if isModelLoading {
            return String(localized: "ai_ollama_loading_model")
        }
        return StatusViewHelpers.statusText(
            recordingStatus: recordingStatus,
            microphoneGranted: microphoneGranted,
            accessibilityGranted: accessibilityGranted,
            enginePreparationState: enginePreparationState
        )
    }

    private var statusSubtitle: String {
        if isModelLoading {
            return enginePreparationState.loadingModelName ?? ""
        }
        if isModelFailed {
            return String(localized: "status_error_subtitle")
        }
        switch recordingStatus {
        case .idle:
            return allPermissionsGranted
                ? String(localized: "status_ready_subtitle")
                : String(localized: "setup_required_subtitle")
        case .recording:
            return String(localized: "status_recording_subtitle")
        case .processing:
            return String(localized: "status_processing_subtitle")
        case .error:
            return ""
        }
    }

    private var keycapBorderColor: Color {
        StatusViewHelpers.keycapBorderColor(
            recordingStatus: recordingStatus,
            microphoneGranted: microphoneGranted,
            accessibilityGranted: accessibilityGranted,
            enginePreparationState: enginePreparationState,
            accentColor: accentColor
        )
    }

    private var keycapContentColor: Color {
        StatusViewHelpers.keycapContentColor(
            recordingStatus: recordingStatus,
            enginePreparationState: enginePreparationState,
            accentColor: accentColor
        )
    }

    var body: some View {
        VStack(spacing: 24) {
            // Keycap with colorful glow
            ZStack {
                // Glow behind keycap — always visible, intensifies when active
                RoundedRectangle(cornerRadius: 20)
                    .fill(keycapBorderColor.opacity(isRecordingActive || isProcessing || isModelLoading || isModelFailed ? 0.3 : 0.15))
                    .frame(width: 130, height: 130)
                    .blur(radius: isRecordingActive || isProcessing || isModelLoading || isModelFailed ? 28 : 20)

                // Keycap
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(nsColor: .controlBackgroundColor),
                                    Color(nsColor: .controlBackgroundColor).opacity(0.8)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(keycapBorderColor, lineWidth: 2.5)
                        )
                        .shadow(color: keycapBorderColor.opacity(0.4), radius: 12, y: 0)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 4)

                    ZStack {
                        Text(verbatim: "fn")
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .foregroundStyle(keycapContentColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(12)
                        Group {
                            if isModelLoading {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(keycapContentColor)
                            } else if isModelFailed {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 22, weight: .medium))
                                    .foregroundStyle(keycapContentColor)
                            } else {
                                Image(systemName: "globe")
                                    .font(.system(size: 24, weight: .medium))
                                    .foregroundStyle(keycapContentColor)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(12)
                    }
                }
                .frame(width: 88, height: 88)
            }

            // Status text + subtitle
            VStack(spacing: 6) {
                Text(statusText)
                    .font(.system(size: 22, weight: .semibold))

                Text(statusSubtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }
}
