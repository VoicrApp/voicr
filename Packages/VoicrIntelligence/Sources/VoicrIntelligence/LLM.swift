import Foundation

/// Top-level entry point to `VoicrIntelligence`:
///
///     guard let provider = LLM.currentProvider(
///         savedVendor: vendor,
///         apiKey: keychainAPIKey,
///         fieldValues: storedFieldValues
///     ) else {
///         // No AI engine — paste the raw transcript, show the setup CTA.
///         return
///     }
///     let polished = try await provider.adapter.request(
///         systemPrompt: rulePrompt,
///         userMessage: transcript
///     )
///
/// Resolution returns `nil` unless a vendor is selected *and* everything it needs
/// is present: credentials for a cloud vendor, a picked model for Ollama, an
/// actually-available system model for Apple Intelligence. `nil` means "AI is
/// off", which is a fully supported state — dictation still transcribes and
/// pastes, and the AI-dependent features show their setup state.
///
/// The factory is pure: it takes the saved vendor plus values the caller pulled
/// from `UserDefaults` / Keychain, so this package stays free of app-specific
/// storage shapes.
public enum LLM {
    /// - Parameter profile: defaults to `.lowLatency`, because every Voicr request
    ///   sits between the user releasing a key and text appearing in their
    ///   document. No call site here can afford a reasoning pass.
    public static func currentProvider(
        savedVendor: LLMVendor?,
        apiKey: String,
        fieldValues: [String: String],
        profile: GenerationProfile = .lowLatency
    ) -> LLMProvider? {
        guard let vendor = savedVendor else { return nil }
        return vendor.provider(apiKey: apiKey, fieldValues: fieldValues, profile: profile)
    }
}
