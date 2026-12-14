import SwiftUI
import ApplicationServices

/// Step 4 — Accessibility access. Required: it's what lets Voicr see the FN key
/// globally, paste into the app you're typing in, read the selection for the
/// Writing Assistant, and expand snippets.
///
/// Same shape as the microphone step — capability bullets, then a permission row —
/// because they ask the same kind of question. macOS gives no callback when this is
/// granted and granting it happens in System Settings, so this polls while visible.
struct AccessibilityStep: View {
    @ObservedObject var model: OnboardingModel

    @State private var isGranted = AXIsProcessTrusted()
    @State private var pollTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(
                symbol: "accessibility",
                titleKey: "onboarding_accessibility_title",
                subtitleKey: "onboarding_accessibility_subtitle"
            )

            Color.clear.frame(height: 56)

            VStack(alignment: .leading, spacing: 16) {
                OnboardingBullet(text: String(localized: "onboarding_accessibility_use_paste"))
                OnboardingBullet(text: String(localized: "onboarding_accessibility_use_selection"))
                OnboardingBullet(text: String(localized: "onboarding_accessibility_use_snippets"))
            }

            Color.clear.frame(height: 42)

            OnboardingPermissionRow(
                title: String(localized: "onboarding_accessibility_row_title"),
                subtitle: String(localized: "onboarding_accessibility_row_subtitle")
            ) {
                control
            }

            Spacer(minLength: 0)

            OnboardingFooter(
                onBack: { model.goBack() },
                primaryTitleKey: "onboarding_continue",
                isPrimaryDisabled: !isGranted,
                onPrimary: { model.advance() }
            )
        }
        .onAppear { startPolling() }
        .onDisappear {
            pollTask?.cancel()
            pollTask = nil
        }
    }

    @ViewBuilder
    private var control: some View {
        if isGranted {
            Label(String(localized: "onboarding_permission_granted"), systemImage: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.green)
        } else {
            Button(String(localized: "onboarding_open_system_settings")) {
                HotKeyManager.requestAccessibilityPermission()
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
        }
    }

    /// There is no notification for an Accessibility grant, so poll while visible.
    /// Cheap (one trust check per second) and it stops as soon as the step is left.
    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task {
            while !Task.isCancelled {
                let granted = AXIsProcessTrusted()
                if granted != isGranted { isGranted = granted }
                if granted { break }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
