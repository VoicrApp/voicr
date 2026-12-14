import Foundation

/// Pure logic for picking which snippet (if any) matches the user's recent
/// keystrokes. Called when the user types a word-boundary character; the
/// matcher receives the buffer of characters typed BEFORE the boundary and
/// returns the snippet whose trigger appears at the end of that buffer with
/// a valid word boundary in front of it.
enum SnippetTriggerMatcher {

    /// Returns the matching enabled snippet (longest trigger wins on tie), or nil.
    ///
    /// The trigger matches when:
    /// - `buffer` ends with `snippet.trigger`, AND
    /// - either the trigger is the entire buffer, OR the character
    ///   immediately preceding the trigger in the buffer is a boundary char.
    ///
    /// Disabled snippets are ignored.
    static func match(buffer: String, snippets: [Snippet]) -> Snippet? {
        snippets
            .filter { $0.isEnabled }
            .filter { !$0.trigger.isEmpty }
            .filter { buffer.hasSuffix($0.trigger) }
            .filter { snippet in
                let triggerCount = snippet.trigger.count
                if buffer.count == triggerCount { return true }
                let precedingIndex = buffer.index(buffer.endIndex, offsetBy: -triggerCount - 1)
                return SnippetValidation.boundaryCharacters.contains(buffer[precedingIndex])
            }
            .max(by: { $0.trigger.count < $1.trigger.count })
    }
}
