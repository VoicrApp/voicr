import Foundation

/// OpenRouter — one key fronting hundreds of routed models, via the OpenAI
/// Chat Completions wire. Branded-with-model-field: the base URL and auth are
/// fixed, but hardcoding one default model would contradict the product's
/// point, so the user enters a model ID (that decision).
public struct OpenRouterAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "OpenRouter"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_openRouter"
    public static let fields: [LLMField] = [
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
        LLMField(id: "model", labelKey: "ai_field_model", isSecret: false,
                 placeholder: "provider/model-id"),
    ]

    // MARK: - Defaults

    public static let baseURL = "https://openrouter.ai/api/v1"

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

    public static func provider(apiKey: String, modelID: String, profile: GenerationProfile = .quality) -> LLMProvider {
        LLMProvider(adapter: OpenRouterAdapter(apiKey: apiKey, modelID: modelID, profile: profile))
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

    /// The user's model is unknown, so the polisher asks for minimal
    /// reasoning kept out of the response. Deliberately NOT `enabled: false` —
    /// mandatory-reasoning models reject that with a 400, while effort+exclude
    /// is accepted everywhere and ignored by non-reasoning models (that
    /// decision).
    var extraBody: [String: Any] {
        profile == .lowLatency ? ["reasoning": ["effort": "low", "exclude": true]] : [:]
    }
}
