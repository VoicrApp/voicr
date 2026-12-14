import Foundation

/// Any OpenAI-compatible endpoint — DigitalOcean Inference, Together,
/// Fireworks, OpenRouter, Ollama (remote), LM Studio (remote), vLLM, etc.
/// Free-text vendor: user supplies base URL, API key, and Fast/Best model IDs.
public struct CustomOpenAIAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "Custom (OpenAI-compatible)"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_customOpenAI"
    public static let fields: [LLMField] = [
        LLMField(id: "baseURL", labelKey: "ai_field_baseURL", isSecret: false),
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
        LLMField(id: "model", labelKey: "ai_field_model", isSecret: false),
    ]

    // MARK: - Instance config

    let baseURL: String
    let apiKey: String
    let modelID: String

    public init(baseURL: String, apiKey: String, modelID: String) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.modelID = modelID
    }

    // MARK: - Provider factory

    public static func provider(
        baseURL: String,
        apiKey: String,
        modelID: String
    ) -> LLMProvider {
        LLMProvider(adapter: CustomOpenAIAdapter(baseURL: baseURL, apiKey: apiKey, modelID: modelID))
    }

    // MARK: - LLMAdapter

    public func testConnection() async -> ConnectionTest {
        await OpenAIChatWire.testConnection(baseURL: baseURL, apiKey: apiKey, modelID: modelID)
    }

    public func request(systemPrompt: String, userMessage: String) async throws -> String {
        try await OpenAIChatWire.request(
            baseURL: baseURL,
            apiKey: apiKey,
            modelID: modelID,
            systemPrompt: systemPrompt,
            userMessage: userMessage
        )
    }
}
