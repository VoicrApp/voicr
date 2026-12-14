import Foundation
import SwiftData

/// Singleton manager for quick access to settings without ModelContext
/// Used by services that don't have access to SwiftUI environment
@MainActor
class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    @Published private(set) var currentLanguage: String = "en"
    @Published private(set) var defaultPrompt: String = "Rewrite this clearly and professionally"
    @Published private(set) var audioFeedback: Bool = true
    @Published private(set) var skipPolishingForDefault: Bool = true
    @Published private(set) var muteAudioWhileRecording: Bool = true

    private var rules: [Rule] = []

    private init() {
        // Initialize with system language
        currentLanguage = AppSettings.detectSystemLanguage()
    }

    // MARK: - Sync with SwiftData

    func sync(settings: AppSettings?, rules: [Rule]) {
        if let settings = settings {
            currentLanguage = settings.language
            // Keep the runtime boundary safe even if an older store is loaded
            // before AppSettings.resolve has had a chance to repair it.
            defaultPrompt = DefaultPromptValidation.clamped(settings.defaultPrompt)
            audioFeedback = settings.audioFeedback
            skipPolishingForDefault = settings.skipPolishingForDefault
            muteAudioWhileRecording = settings.muteAudioWhileRecording
        }
        self.rules = rules
        Log.settings.debug("SettingsManager.sync: loaded \(rules.count) rules, skipPolishingForDefault=\(self.skipPolishingForDefault)")
    }

    // MARK: - Rule Matching

    func getPromptForContext(_ context: AppContext) -> String {
        Log.settings.debug("getPromptForContext: checking \(self.rules.count) rules for \(context.bundleIdentifier ?? "nil")")

        // Try to find app-specific rule
        if let bundleId = context.bundleIdentifier {
            if let rule = rules.first(where: { $0.matches(bundleId: bundleId) }) {
                Log.settings.debug("  MATCHED app rule: '\(rule.name)'")
                return rule.prompt
            }
        }

        // Fall back to default prompt
        Log.settings.debug("  NO MATCH - using default prompt")
        return defaultPrompt
    }

    func getRule(for context: AppContext) -> Rule? {
        guard let bundleId = context.bundleIdentifier else { return nil }
        return rules.first { $0.matches(bundleId: bundleId) }
    }

    /// Determines if polishing should be skipped for the given context.
    /// Returns true only when no rule matches AND skipPolishingForDefault is enabled.
    func shouldSkipPolishing(for context: AppContext) -> Bool {
        // If a rule matches, always use polishing with that rule's prompt
        if getRule(for: context) != nil {
            return false
        }
        // No rule matched - check global setting
        return skipPolishingForDefault
    }
}
