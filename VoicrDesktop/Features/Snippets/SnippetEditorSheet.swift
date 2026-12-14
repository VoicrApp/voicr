import SwiftUI
import SwiftData

struct SnippetEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let snippet: Snippet?
    /// Triggers used by other snippets — excluded when editing an existing snippet.
    let existingTriggers: [String]
    let onCreate: (Snippet) -> Void

    @State private var trigger = ""
    @State private var expansion = ""

    private var isEditing: Bool { snippet != nil }

    private var validationError: SnippetValidationError? {
        SnippetValidation.validate(
            trigger: trigger,
            expansion: expansion,
            existingTriggers: existingTriggers
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("cancel") {
                    dismiss()
                }
                .keyboardShortcut(.escape, modifiers: [])

                Spacer()

                Text(isEditing ? "edit_snippet" : "new_snippet")
                    .font(.headline)

                Spacer()

                Button("save") {
                    save()
                    dismiss()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(validationError != nil)
            }
            .padding()

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    triggerSection
                    expansionSection
                }
                .padding(24)
            }
        }
        .frame(width: 520, height: 460)
        .onAppear {
            if let snippet = snippet {
                trigger = snippet.trigger
                expansion = snippet.expansion
            }
        }
    }

    // MARK: - Trigger Section

    private var triggerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("snippet_trigger")
                .font(.subheadline)
                .fontWeight(.medium)

            TextField("snippet_trigger_placeholder", text: $trigger)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled()

            if let error = triggerError {
                Text(localizedErrorMessage(error))
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                Text("snippet_trigger_hint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Expansion Section

    private var expansionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("snippet_expansion")
                .font(.subheadline)
                .fontWeight(.medium)

            TextEditor(text: $expansion)
                .font(.body)
                .frame(height: 160)
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                )
                .overlay(alignment: .topLeading) {
                    if expansion.isEmpty {
                        Text("snippet_expansion_placeholder")
                            .font(.body)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }

            if let error = expansionError {
                Text(localizedErrorMessage(error))
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                Text("snippet_expansion_hint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Validation routing

    private var triggerError: SnippetValidationError? {
        switch validationError {
        case .triggerTooShort, .triggerTooLong, .triggerHasWhitespace,
             .triggerHasBoundaryChar, .triggerDuplicate:
            return validationError
        default:
            return nil
        }
    }

    private var expansionError: SnippetValidationError? {
        validationError == .expansionEmpty ? .expansionEmpty : nil
    }

    private func localizedErrorMessage(_ error: SnippetValidationError) -> LocalizedStringKey {
        switch error {
        case .triggerTooShort: return "snippet_error_trigger_too_short"
        case .triggerTooLong: return "snippet_error_trigger_too_long"
        case .triggerHasWhitespace: return "snippet_error_trigger_whitespace"
        case .triggerHasBoundaryChar: return "snippet_error_trigger_boundary_char"
        case .triggerDuplicate: return "snippet_error_trigger_duplicate"
        case .expansionEmpty: return "snippet_error_expansion_empty"
        }
    }

    // MARK: - Save

    private func save() {
        if let snippet = snippet {
            snippet.trigger = trigger
            snippet.expansion = expansion
            snippet.updatedAt = Date()
            do {
                try modelContext.save()
            } catch {
                Log.snippets.error("Failed to save snippet edit: \(error)")
            }
        } else {
            let newSnippet = Snippet(trigger: trigger, expansion: expansion)
            onCreate(newSnippet)
        }
    }
}
