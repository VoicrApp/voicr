import Foundation
import SwiftData

@Model
final class Recording {
    var id: UUID
    var content: String
    var createdAt: Date
    var language: String
    var appliedRuleId: UUID?
    var contextApp: String?

    init(
        id: UUID = UUID(),
        content: String,
        createdAt: Date = Date(),
        language: String,
        appliedRuleId: UUID? = nil,
        contextApp: String? = nil
    ) {
        self.id = id
        self.content = content
        self.createdAt = createdAt
        self.language = language
        self.appliedRuleId = appliedRuleId
        self.contextApp = contextApp
    }

    var preview: String {
        let maxLength = 100
        if content.count <= maxLength {
            return content
        }
        return String(content.prefix(maxLength)) + "..."
    }
}
