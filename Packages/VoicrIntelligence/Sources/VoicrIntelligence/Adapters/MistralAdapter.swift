import Foundation

/// Mistral (La Plateforme) — hosted via the OpenAI Chat Completions wire.
/// Pinned to a dated model rather than a `-latest` alias: the polisher relies
/// on `reasoning_effort: "none"`, which only some Mistral models accept, so an
/// alias moving to a model that always reasons would break it silently.
public struct MistralAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "Mistral"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_mistral"
    public static let fields: [LLMField] = [
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
    ]

    // MARK: - Defaults

    public static let baseURL = "https://api.mistral.ai/v1"
    /// Mistral Small 4. Large 3 and Medium 3.5 retire on 2027-04-30, and
    /// their successor, Large 4, always reasons (lowest level `low`), so
    /// Small 4 is the current model that can answer without reasoning.
    public static let defaultModelID = "mistral-small-2603"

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
        LLMProvider(adapter: MistralAdapter(apiKey: apiKey, modelID: defaultModelID, profile: profile))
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

    /// Small 4 accepts `none` and `high`; with `none` it skips the thinking
    /// chunk and returns plain-string content. With reasoning on, content is a
    /// list of thinking and text chunks — `OpenAIChatWire.extractContent`
    /// keeps only the parts that carry a `text` field.
    var extraBody: [String: Any] {
        profile == .lowLatency ? ["reasoning_effort": "none"] : [:]
    }
}
