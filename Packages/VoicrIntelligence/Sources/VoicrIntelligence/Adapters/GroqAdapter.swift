import Foundation

/// Groq — hosted via the OpenAI Chat Completions wire. Groq's strength is
/// inference speed, not tier diversity; one hardcoded model.
public struct GroqAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "Groq"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_groq"
    public static let fields: [LLMField] = [
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
    ]

    // MARK: - Defaults

    public static let baseURL = "https://api.groq.com/openai/v1"
    /// Groq's suggested replacement for `llama-3.3-70b-versatile`, which left
    /// the free and developer tiers on 2026-08-16. The only production-tier
    /// chat model of that class on Groq.
    public static let defaultModelID = "openai/gpt-oss-120b"

    // MARK: - Instance config

    let apiKey: String
    let modelID: String
    let profile: GenerationProfile

    public init(apiKey: String, modelID: String, profile: GenerationProfile = .quality) {
        self.apiKey = apiKey
        self.modelID = modelID
        self.profile = profile
    }

    // MARK: - Provider factory

    public static func provider(apiKey: String, profile: GenerationProfile = .quality) -> LLMProvider {
        LLMProvider(adapter: GroqAdapter(apiKey: apiKey, modelID: defaultModelID, profile: profile))
    }

    // MARK: - LLMAdapter

    public func testConnection() async -> ConnectionTest {
        await OpenAIChatWire.testConnection(baseURL: Self.baseURL, apiKey: apiKey, modelID: modelID)
    }

    public func request(systemPrompt: String, userMessage: String) async throws -> String {
        try await OpenAIChatWire.request(
            baseURL: Self.baseURL,
            apiKey: apiKey,
            modelID: modelID,
            systemPrompt: systemPrompt,
            userMessage: userMessage,
            extraBody: extraBody
        )
    }

    /// gpt-oss always reasons — Groq offers no off switch — so the polisher
    /// asks for the lowest documented level. Reasoning comes back in a
    /// separate `reasoning` field we never read; `include_reasoning: false`
    /// drops it from the payload on every profile.
    var extraBody: [String: Any] {
        var body: [String: Any] = ["include_reasoning": false]
        if profile == .lowLatency {
            body["reasoning_effort"] = "low"
        }
        return body
    }
}
