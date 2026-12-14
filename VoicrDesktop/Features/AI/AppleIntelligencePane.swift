import SwiftUI
import VoicrIntelligence

/// The On-Device configure layout: nothing to enter, so the pane's job is to say
/// whether Apple Intelligence can run and let the user switch to it.
///
/// Shaped like `CloudProviderPane` and `OllamaPane` — detail, action row, privacy
/// note — so the three tabs of the AI engine sheet don't each invent a layout.
/// The unavailable case replaces the action rather than greying it out: a disabled
/// button explains nothing, and every reason here has its own fix.
struct AppleIntelligencePane: View {
    @Binding var testResult: ConnectionTest?
    @Binding var isTesting: Bool
    /// Why it can't run, or nil when it can. Owned by the sheet, which re-reads it
    /// when the app activates — turning Apple Intelligence on in System Settings
    /// and coming back must update this pane, not leave a dead option selected.
    let unavailability: AppleIntelligenceAdapter.Unavailability?

    @ObservedObject private var aiSettings = AISettings.shared
    @ObservedObject private var aiEngine = AIEngine.shared

    private var isActive: Bool {
        aiSettings.vendor == .appleIntelligence && aiEngine.isConfigured
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let reason = unavailability {
                unavailableState(reason)
            } else {
                availableState
            }

            Color.clear.frame(height: 18)

            OnboardingBullet(text: String(localized: "ai_ondevice_privacy_note"), isEmphasised: true)
        }
    }

    private var availableState: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "ai_ondevice_available"))
                .font(.system(size: 13, weight: .medium))

            Color.clear.frame(height: 6)

            Text(String(localized: "ai_ondevice_available_detail"))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Color.clear.frame(height: 14)

            OnboardingInfoRow(message: String(localized: "ai_ondevice_quality_note"))

            Color.clear.frame(height: 20)

            HStack(spacing: 12) {
                if isActive {
                    Label(String(localized: "ai_in_use"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.green)
                    Button(String(localized: "ai_test_again"), action: activate)
                        .controlSize(.large)
                        .disabled(isTesting)
                } else {
                    Button(String(localized: "ai_test_and_use"), action: activate)
                        .controlSize(.large)
                        .buttonStyle(.borderedProminent)
                        .disabled(isTesting)
                }
                if isTesting {
                    ProgressView().controlSize(.small)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func unavailableState(_ reason: AppleIntelligenceAdapter.Unavailability) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingWarningRow(message: AppleIntelligenceCopy.message(for: reason))
            // Only offered where it leads somewhere: an ineligible Mac or an old
            // macOS has nothing to toggle.
            if AppleIntelligenceCopy.isFixableInSettings(reason) {
                HStack(spacing: 12) {
                    Button(String(localized: "onboarding_open_system_settings")) {
                        AppleIntelligenceCopy.openSettings()
                    }
                    .controlSize(.large)
                    .buttonStyle(.borderedProminent)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    /// Verify before promoting, exactly as the other panes do — Apple Intelligence
    /// can report itself available and still refuse the first request.
    private func activate() {
        isTesting = true
        testResult = nil
        Task {
            let result = await AIEngine.shared.testConnection(vendor: .appleIntelligence)
            if result == .ok {
                aiSettings.vendor = .appleIntelligence
            }
            testResult = result
            isTesting = false
        }
    }
}
