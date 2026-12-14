import Foundation

/// Google Gemini — hosted `generateContent` API.
public struct GeminiAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "Google Gemini"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_gemini"
    public static let fields: [LLMField] = [
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
    ]

    // MARK: - Defaults

    public static let baseURL = "https://generativelanguage.googleapis.com"
    /// The current model that still accepts `thinkingLevel: "minimal"`, so the
    /// polisher keeps its no-reasoning-pass contract. (`gemini-3.5-flash` now
    /// routes to 3.6 Flash, which doesn't document `minimal`.)
    public static let defaultModelID = "gemini-3.5-flash-lite"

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
        LLMProvider(adapter: GeminiAdapter(apiKey: apiKey, modelID: defaultModelID, profile: profile))
    }

    // MARK: - LLMAdapter

    public func testConnection() async -> ConnectionTest {
        guard let url = Self.url(modelID: modelID) else {
            return .network("Invalid base URL")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        let body: [String: Any] = [
            "contents": [["parts": [["text": "Hi"]]]],
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        return await sendProbe(request)
    }

    public func request(systemPrompt: String, userMessage: String) async throws -> String {
        let httpRequest = try Self.buildRequest(
            apiKey: apiKey,
            modelID: modelID,
            systemPrompt: systemPrompt,
            userMessage: userMessage,
            profile: profile
        )

        let (status, data) = try await sendGeneration(httpRequest)
        if !(200..<300).contains(status) {
            throw mapGenerationStatus(status, body: data)
        }
        guard let text = Self.extractContent(data) else {
            throw LLMGenerationError.empty
        }
        return text
    }

    /// Builds the generation `URLRequest` without sending it, so the request
    /// shape — including the polish-mode thinking control — is assertable
    /// offline.
    static func buildRequest(
        apiKey: String,
        modelID: String,
        systemPrompt: String,
        userMessage: String,
        profile: GenerationProfile
    ) throws -> URLRequest {
        guard let url = Self.url(modelID: modelID) else {
            throw LLMGenerationError.network("Invalid base URL")
        }

        var httpRequest = URLRequest(url: url)
        httpRequest.httpMethod = "POST"
        httpRequest.timeoutInterval = 60
        httpRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        httpRequest.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        var body: [String: Any] = [
            "systemInstruction": ["parts": [["text": systemPrompt]]],
            "contents": [["role": "user", "parts": [["text": userMessage]]]],
        ]
        // No `temperature`: Google deprecated sampling parameters from Gemini
        // 3.6 (ignored now, a 400 on future models).
        if profile == .lowLatency {
            // `minimal` is the documented floor (full off doesn't exist), and
            // the legacy thinkingBudget must not be mixed in — 400. Only some
            // models accept `minimal` (3.5 Flash-Lite does; 3.6 and 3.8 Flash
            // don't) — re-check before changing `defaultModelID`. that decision.
            body["generationConfig"] = ["thinkingConfig": ["thinkingLevel": "minimal"]]
        }
        httpRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        return httpRequest
    }

    static func url(modelID: String) -> URL? {
        URL(string: joinedURL(baseURL, "/v1beta/models/\(modelID):generateContent"))
    }

    /// Gemini returns `{ candidates: [{ content: { parts: [{ text: "…" }] } }] }`.
    /// Join all text parts from the first candidate.
    static func extractContent(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = object["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]]
        else { return nil }

        let texts = parts.compactMap { $0["text"] as? String }
        let joined = texts.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }
}
