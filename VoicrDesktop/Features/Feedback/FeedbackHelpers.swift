import Foundation

/// Pure logic extracted from FeedbackSheet for testability
enum FeedbackHelpers {

    /// Checks if a feedback message is effectively empty (whitespace-only counts as empty)
    static func isMessageEmpty(_ message: String) -> Bool {
        message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Builds a mailto URL for sending feedback
    static func buildMailtoURL(to email: String, subject: String, body: String) -> URL? {
        guard let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let encodedBody = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        let mailtoString = "mailto:\(email)?subject=\(encodedSubject)&body=\(encodedBody)"
        return URL(string: mailtoString)
    }
}
