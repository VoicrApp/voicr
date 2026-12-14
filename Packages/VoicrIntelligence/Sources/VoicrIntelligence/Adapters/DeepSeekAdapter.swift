import Foundation

/// DeepSeek — hosted via the OpenAI Chat Completions wire. Flash is the
/// high-throughput workhorse tier; do not fall back to the legacy
/// `deepseek-chat` alias (retired 2026-07-24) or to `deepseek-v4-flash`
/// (only routed to V4.1 Flash temporarily since 2026-09-10).
public struct DeepSeekAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "DeepSeek"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_deepseek"
    public static let fields: [LLMField] = [
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
    ]

    // MARK: - Defaults

    public static let baseURL = "https://api.deepseek.com/v1"
    public static let defaultModelID = "deepseek-flash"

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
        LLMProvider(adapter: DeepSeekAdapter(apiKey: apiKey, modelID: defaultModelID, profile: profile))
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

    /// DeepSeek Flash thinks by default (reasoning_content we never read, but
    /// the latency is real); the polisher disables it (that decision).
    var extraBody: [String: Any] {
        profile == .lowLatency ? ["thinking": ["type": "disabled"]] : [:]
    }
}
