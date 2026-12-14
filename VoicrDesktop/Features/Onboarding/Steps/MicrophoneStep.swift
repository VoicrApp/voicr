import SwiftUI
import AVFoundation

/// Step 3 — microphone access. Required: without it there is nothing to record.
///
/// Laid out as the design has it: a permission row carrying the grant control, and
/// a privacy note below. The row's trailing control is what changes between states,
/// so the layout stays put as the user moves through them.
struct MicrophoneStep: View {
    @ObservedObject var model: OnboardingModel

    @State private var status = AVCaptureDevice.authorizationStatus(for: .audio)

    private var isGranted: Bool { status == .authorized }

    /// Once denied, macOS never prompts again — the only route left is System Settings.
    private var isBlocked: Bool { status == .denied || status == .restricted }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(
                symbol: "mic",
                titleKey: "onboarding_microphone_title",
                subtitleKey: "onboarding_microphone_subtitle"
            )

            Color.clear.frame(height: 62)

            OnboardingPermissionRow(
                title: String(localized: "onboarding_microphone_row_title"),
                subtitle: rowSubtitle
            ) {
                control
            }

            Color.clear.frame(height: 36)

            OnboardingBullet(
                text: String(localized: "onboarding_microphone_privacy"),
                isEmphasised: true
            )

            Spacer(minLength: 0)

            OnboardingFooter(
                onBack: { model.goBack() },
                primaryTitleKey: "onboarding_continue",
                isPrimaryDisabled: !isGranted,
                onPrimary: { model.advance() }
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // They may have granted it in System Settings while we were in the
            // background — re-check rather than making them restart onboarding.
            status = AVCaptureDevice.authorizationStatus(for: .audio)
        }
    }

    private var rowSubtitle: String {
        isBlocked
            ? String(localized: "onboarding_microphone_row_denied")
            : String(localized: "onboarding_microphone_row_subtitle")
    }

    @ViewBuilder
    private var control: some View {
        if isGranted {
            Label(String(localized: "onboarding_permission_granted"), systemImage: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.green)
        } else if isBlocked {
            Button(String(localized: "onboarding_open_system_settings")) {
                openPrivacySettings()
            }
            .controlSize(.large)
        } else {
            Button(String(localized: "onboarding_microphone_enable")) {
                request()
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
        }
    }

    private func request() {
        AVCaptureDevice.requestAccess(for: .audio) { _ in
            DispatchQueue.main.async {
                status = AVCaptureDevice.authorizationStatus(for: .audio)
            }
        }
    }

    private func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
