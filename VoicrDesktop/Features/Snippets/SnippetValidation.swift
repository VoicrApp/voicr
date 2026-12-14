import Foundation

enum SnippetValidationError: Error, Equatable {
    case triggerTooShort
    case triggerTooLong
    case triggerHasWhitespace
    case triggerHasBoundaryChar
    case expansionEmpty
    case triggerDuplicate
}

/// Pure validation logic for the Snippet editor. Also exposes the canonical
/// boundary character set used by the trigger matcher and the keystroke
/// buffer service.
enum SnippetValidation {
    static let minTriggerLength = 2
    static let maxTriggerLength = 30

    /// Characters that end a "word" and so are eligible to fire a snippet
    /// expansion when typed. A trigger cannot itself contain any of these.
    static let boundaryCharacters: Set<Character> = [
        " ", "\t", "\n", "\r",
        ".", ",", ";", ":", "!", "?",
        "(", ")", "[", "]", "{", "}",
        "\"", "'",
    ]

    /// Returns nil on success, or the first validation error encountered.
    static func validate(
        trigger: String,
        expansion: String,
        existingTriggers: [String]
    ) -> SnippetValidationError? {
        if trigger.count < minTriggerLength { return .triggerTooShort }
        if trigger.count > maxTriggerLength { return .triggerTooLong }
        if trigger.contains(where: { $0.isWhitespace }) { return .triggerHasWhitespace }
        if trigger.contains(where: { boundaryCharacters.contains($0) }) { return .triggerHasBoundaryChar }
        if expansion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .expansionEmpty }
        if existingTriggers.contains(trigger) { return .triggerDuplicate }
        return nil
    }

    static func isValid(trigger: String, expansion: String, existingTriggers: [String]) -> Bool {
        validate(trigger: trigger, expansion: expansion, existingTriggers: existingTriggers) == nil
    }
}
