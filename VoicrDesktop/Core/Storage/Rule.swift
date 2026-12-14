import Foundation
import SwiftData

@Model
final class Rule {
    var id: UUID
    var name: String
    var target: String              // Bundle ID for the app
    var prompt: String
    var isEnabled: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        target: String,
        prompt: String,
        isEnabled: Bool = true,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.target = target
        self.prompt = prompt
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Check if this rule matches the given bundle ID
    func matches(bundleId: String?) -> Bool {
        guard isEnabled else { return false }
        return bundleId?.lowercased() == target.lowercased()
    }
}
