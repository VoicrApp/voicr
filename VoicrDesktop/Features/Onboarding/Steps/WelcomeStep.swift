import SwiftUI

/// Step 1 — a centered hero that says what Voicr is.
///
/// The subtitle names all three tools outright rather than listing them as
/// features: someone who reads one sentence should come away knowing this is a
/// dictation app, a note taker and a writing assistant at once.
struct WelcomeStep: View {
    @ObservedObject var model: OnboardingModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.primary.opacity(0.92))
                Text(verbatim: "V")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(Color(nsColor: .windowBackgroundColor))
            }
            .frame(width: 88, height: 88)

            Spacer(minLength: 26)

            Text(String(localized: "onboarding_welcome_title"))
                .font(.system(size: 30, weight: .bold))

            Spacer(minLength: 12)

            Text(String(localized: "onboarding_welcome_subtitle"))
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 520)

            Spacer(minLength: 30)

            Button(String(localized: "onboarding_get_started")) {
                model.advance()
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)

            Spacer(minLength: 20)

            Text(String(localized: "onboarding_welcome_footer"))
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }
}
