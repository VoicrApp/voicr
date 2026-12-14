import Foundation

/// Together AI — open-model serving via the OpenAI Chat Completions wire.
/// Branded-with-model-field: the 180+ model catalog is too large and rotates
/// too often to hardcode a default, so the user enters a model ID (that decision).
public struct TogetherAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "Together AI"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_together"
    public static let fields: [LLMField] = [
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
        LLMField(id: "model", labelKey: "ai_field_model", isSecret: false,
                 placeholder: "organization/model-id"),
    ]

    // MARK: - Defaults

    public static let baseURL = "https://api.together.xyz/v1"

    // MARK: - Instance config

    let apiKey: String
    let modelID: String

    public init(apiKey: String, modelID: String) {
        self.apiKey = apiKey
        self.modelID = modelID
    }

    // MARK: - Provider factory

    public static func provider(apiKey: String, modelID: String) -> LLMProvider {
        LLMProvider(adapter: TogetherAdapter(apiKey: apiKey, modelID: modelID))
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
            userMessage: userMessage
        )
    }
}
