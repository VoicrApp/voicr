import SwiftUI

struct PermissionsSectionView: View {
    let microphoneGranted: Bool
    let accessibilityGranted: Bool
    let onRequestMicrophone: () -> Void
    let onRequestAccessibility: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            // Wide: side by side
            HStack(spacing: 12) {
                cards
            }

            // Narrow: stacked
            VStack(spacing: 12) {
                cards
            }
        }
    }

    @ViewBuilder
    private var cards: some View {
        if !microphoneGranted {
            PermissionCard(
                icon: "mic.fill",
                title: String(localized: "microphone"),
                description: String(localized: "microphone_description"),
                action: onRequestMicrophone
            )
        }

        if !accessibilityGranted {
            PermissionCard(
                icon: "hand.raised.fill",
                title: String(localized: "accessibility"),
                description: String(localized: "accessibility_description"),
                action: onRequestAccessibility
            )
        }
    }
}

// MARK: - Permission Card

private struct PermissionCard: View {
    let icon: String
    let title: String
    let description: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(.orange)

            VStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))

                Text(description)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(String(localized: "enable")) {
                action()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(0.4), lineWidth: 1)
        )
    }
}
