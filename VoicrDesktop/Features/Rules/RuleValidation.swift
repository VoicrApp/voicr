import Foundation

/// Pure validation logic extracted from RuleEditorSheet for testability
enum RuleValidation {

    /// Validates rule editor form fields
    static func isValid(appBundleId: String, prompt: String) -> Bool {
        !appBundleId.isEmpty &&
        !prompt.trimmingCharacters(in: .whitespaces).isEmpty &&
        prompt.count <= 500
    }
}
