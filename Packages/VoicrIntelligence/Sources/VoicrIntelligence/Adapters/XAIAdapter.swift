import Foundation

/// xAI Grok — hosted via the OpenAI Chat Completions wire. Grok doesn't
/// currently expose a meaningful Fast vs Best split; both tiers route to
/// the same model.
public struct XAIAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "xAI Grok"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_xai"
    public static let fields: [LLMField] = [
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
    ]

    // MARK: - Defaults

    public static let baseURL = "https://api.x.ai/v1"
    public static let defaultModelID = "grok-4.3"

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
        LLMProvider(adapter: XAIAdapter(apiKey: apiKey, modelID: defaultModelID, profile: profile))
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

    /// Grok 4.3 reasons at `low` effort by default; the polisher runs
    /// reasoning-free (`none` is a documented level). Newer Grok models
    /// (4.5–4.7) can't turn reasoning off, which is why the default stays 4.3.
    var extraBody: [String: Any] {
        profile == .lowLatency ? ["reasoning_effort": "none"] : [:]
    }
}
