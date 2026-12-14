import SwiftUI
import AppKit

struct FeedbackSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""

    private let supportEmail = "a@voicr.pro"

    private var isMessageEmpty: Bool {
        FeedbackHelpers.isMessageEmpty(message)
    }

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                Text(String(localized: "send_feedback"))
                    .font(.headline)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            // Message input
            ZStack(alignment: .topLeading) {
                TextEditor(text: $message)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                    )

                // Placeholder
                if message.isEmpty {
                    Text(String(localized: "feedback_placeholder"))
                        .font(.body)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 16)
                        .allowsHitTesting(false)
                }
            }
            .frame(minHeight: 150)

            // Bugs are easier to follow up on GitHub than by email.
            HStack(spacing: 4) {
                Image(systemName: "ladybug")
                    .foregroundStyle(.secondary)
                Link(String(localized: "feedback_report_on_github"), destination: URL(string: AppLinks.newIssue)!)
                Spacer()
            }
            .font(.callout)

            // Buttons
            HStack {
                Button(String(localized: "cancel")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button(String(localized: "send")) {
                    sendFeedback()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(isMessageEmpty)
            }
        }
        .padding(20)
        .frame(width: 400, height: 330)
    }

    private func sendFeedback() {
        if let url = FeedbackHelpers.buildMailtoURL(
            to: supportEmail,
            subject: "Voicr Feedback",
            body: message
        ) {
            NSWorkspace.shared.open(url)
        }

        dismiss()
    }
}

#Preview {
    FeedbackSheet()
}
