import Foundation
import SwiftData

@Model
final class Correction {
    var id: UUID
    var name: String
    var prompt: String
    var isEnabled: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        prompt: String,
        isEnabled: Bool = true,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.prompt = prompt
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Installs the starter correction set once per app profile.
///
/// The UserDefaults marker distinguishes a genuinely fresh profile from a user
/// who intentionally deleted every correction. Existing corrections are never
/// overwritten or supplemented during an upgrade.
enum DefaultCorrections {
    static let seededDefaultsKey = "voicr.corrections.defaultsSeeded"

    struct Definition: Equatable {
        let name: String
        let prompt: String
    }

    static let definitions: [Definition] = [
        Definition(
            name: "Fix grammar",
            prompt: "Fix grammar, spelling, and punctuation while preserving the original meaning, language, and tone."
        ),
        Definition(
            name: "Make it casual",
            prompt: "Rewrite the text in a natural, casual tone while preserving the original meaning and language."
        ),
        Definition(
            name: "Make it polite",
            prompt: "Rewrite the text in a polite, respectful tone while preserving the original meaning and language."
        ),
    ]

    /// Returns `true` only when the three defaults were inserted and saved.
    @MainActor
    @discardableResult
    static func seedIfNeeded(
        in context: ModelContext,
        defaults: UserDefaults = .standard
    ) -> Bool {
        guard !defaults.bool(forKey: seededDefaultsKey) else { return false }

        do {
            let existing = try context.fetch(FetchDescriptor<Correction>())
            guard existing.isEmpty else {
                defaults.set(true, forKey: seededDefaultsKey)
                Log.correction.debug("Default corrections skipped: existing corrections found")
                return false
            }

            for definition in definitions {
                context.insert(Correction(name: definition.name, prompt: definition.prompt))
            }
            try context.save()
            defaults.set(true, forKey: seededDefaultsKey)
            Log.correction.info("Installed \(definitions.count) default corrections")
            return true
        } catch {
            Log.correction.error("Failed to install default corrections: \(error)")
            return false
        }
    }
}
