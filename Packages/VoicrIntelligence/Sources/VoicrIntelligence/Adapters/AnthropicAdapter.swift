import Foundation

/// Anthropic Claude — hosted Anthropic Messages API.
public struct AnthropicAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "Anthropic Claude"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_anthropic"
    public static let fields: [LLMField] = [
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
    ]

    // MARK: - Defaults

    public static let baseURL = "https://api.anthropic.com"
    public static let defaultModelID = "claude-sonnet-5-5"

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
        LLMProvider(adapter: AnthropicAdapter(apiKey: apiKey, modelID: defaultModelID, profile: profile))
    }

    // MARK: - LLMAdapter

    public func testConnection() async -> ConnectionTest {
        await AnthropicMessagesWire.testConnection(baseURL: Self.baseURL, apiKey: apiKey, modelID: modelID)
    }

    public func request(systemPrompt: String, userMessage: String) async throws -> String {
        try await AnthropicMessagesWire.request(
            baseURL: Self.baseURL,
            apiKey: apiKey,
            modelID: modelID,
            systemPrompt: systemPrompt,
            userMessage: userMessage,
            extraBody: extraBody
        )
    }

    /// Request shaping for the hardcoded model (that decision). Sonnet 5.5
    /// thinks by default and returns a 400 for `{type: "disabled"}`;
    /// `between_tools` is its documented thinking-off setting (Sonnet 5.5
    /// only, valid at effort `high` or below). Sent on both profiles: thinking
    /// would count against the wire's 2,048-token `max_tokens` and could
    /// truncate a long summary. The polisher additionally runs at effort
    /// `low` to trim latency.
    var extraBody: [String: Any] {
        var body: [String: Any] = ["thinking": ["type": "between_tools"]]
        if profile == .lowLatency {
            body["output_config"] = ["effort": "low"]
        }
        return body
    }
}
