import Foundation

/// Fireworks AI — open-model serving via the OpenAI Chat Completions wire.
/// Branded-with-model-field: the serverless catalog rotates, so a hardcoded
/// default could start returning 404 mid-release; the user enters an
/// account-scoped model ID instead (that decision).
public struct FireworksAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "Fireworks AI"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_fireworks"
    public static let fields: [LLMField] = [
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
        LLMField(id: "model", labelKey: "ai_field_model", isSecret: false,
                 placeholder: "accounts/fireworks/models/…"),
    ]

    // MARK: - Defaults

    public static let baseURL = "https://api.fireworks.ai/inference/v1"

    // MARK: - Instance config

    let apiKey: String
    let modelID: String

    public init(apiKey: String, modelID: String) {
        self.apiKey = apiKey
        self.modelID = modelID
    }

    // MARK: - Provider factory

    public static func provider(apiKey: String, modelID: String) -> LLMProvider {
        LLMProvider(adapter: FireworksAdapter(apiKey: apiKey, modelID: modelID))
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
