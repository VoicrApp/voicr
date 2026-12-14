import Foundation

/// OpenAI — hosted Chat Completions API.
public struct OpenAIAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "OpenAI"
    public static let isRecommended = true
    public static let taglineKey: LocalizedStringResource = "ai_tagline_openAI"
    public static let fields: [LLMField] = [
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
    ]

    // MARK: - Defaults

    public static let baseURL = "https://api.openai.com/v1"
    /// OpenAI's named replacement for `gpt-4.1-2025-04-14` (shut down
    /// 2027-01-14).
    public static let defaultModelID = "gpt-6-luna"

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
        LLMProvider(adapter: OpenAIAdapter(apiKey: apiKey, modelID: defaultModelID, profile: profile))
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

    /// GPT-6 Luna reasons at `medium` by default; the polisher runs
    /// reasoning-free (`none` is a documented level on Luna).
    var extraBody: [String: Any] {
        profile == .lowLatency ? ["reasoning_effort": "none"] : [:]
    }
}
