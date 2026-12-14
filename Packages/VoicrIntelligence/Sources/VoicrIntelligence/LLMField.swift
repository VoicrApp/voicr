import Foundation

/// UI-facing metadata for one credential / config input. Each adapter declares
/// the fields it needs; Settings + Onboarding render them.
public struct LLMField: Identifiable, Sendable {
    public let id: String                  // "apiKey", "region", "fastModel", …
    public let labelKey: LocalizedStringResource
    public let isSecret: Bool
    /// Verbatim example shown as the empty-field prompt (e.g. a model-ID
    /// shape like "accounts/fireworks/models/…"). Technical literals, never
    /// localized.
    public let placeholder: String?

    public init(id: String, labelKey: LocalizedStringResource, isSecret: Bool, placeholder: String? = nil) {
        self.id = id
        self.labelKey = labelKey
        self.isSecret = isSecret
        self.placeholder = placeholder
    }
}
