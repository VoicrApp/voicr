import Foundation

/// Azure OpenAI — OpenAI Chat shape with deployment-in-URL routing and an
/// `api-key` header. Free-text vendor: user supplies endpoint, API version,
/// API key, and Fast/Best deployment names.
public struct AzureOpenAIAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "Azure OpenAI"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_azureOpenAI"
    public static let fields: [LLMField] = [
        LLMField(id: "endpoint", labelKey: "ai_field_endpoint", isSecret: false),
        LLMField(id: "apiVersion", labelKey: "ai_field_apiVersion", isSecret: false),
        LLMField(id: "apiKey", labelKey: "ai_field_apiKey", isSecret: true),
        LLMField(id: "deployment", labelKey: "ai_field_deployment", isSecret: false),
    ]

    // MARK: - Instance config

    let endpoint: String
    let apiVersion: String
    let apiKey: String
    let deployment: String

    public init(endpoint: String, apiVersion: String, apiKey: String, deployment: String) {
        self.endpoint = endpoint
        self.apiVersion = apiVersion
        self.apiKey = apiKey
        self.deployment = deployment
    }

    // MARK: - Provider factory

    public static func provider(
        endpoint: String,
        apiVersion: String,
        apiKey: String,
        deployment: String
    ) -> LLMProvider {
        LLMProvider(adapter: AzureOpenAIAdapter(endpoint: endpoint, apiVersion: apiVersion,
                                                apiKey: apiKey, deployment: deployment))
    }

    // MARK: - LLMAdapter

    public func testConnection() async -> ConnectionTest {
        guard let url = makeURL() else {
            return .network("Invalid endpoint URL")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "api-key")

        let body: [String: Any] = [
            "messages": [["role": "user", "content": "Hi"]],
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        return await sendProbe(request)
    }

    public func request(systemPrompt: String, userMessage: String) async throws -> String {
        guard let url = makeURL() else {
            throw LLMGenerationError.network("Invalid endpoint URL")
        }

        var httpRequest = URLRequest(url: url)
        httpRequest.httpMethod = "POST"
        httpRequest.timeoutInterval = 60
        httpRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        httpRequest.setValue(apiKey, forHTTPHeaderField: "api-key")

        let body = Self.generationBody(systemPrompt: systemPrompt, userMessage: userMessage)
        httpRequest.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (status, data) = try await sendGeneration(httpRequest)
        if !(200..<300).contains(status) {
            throw mapGenerationStatus(status, body: data)
        }
        guard let text = OpenAIChatWire.extractContent(data) else {
            throw LLMGenerationError.empty
        }
        return text
    }

    /// The chat body for one generation. No `temperature`: GPT-6-family
    /// deployments reject it (see OpenAIChatWire).
    static func generationBody(systemPrompt: String, userMessage: String) -> [String: Any] {
        [
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userMessage],
            ],
        ]
    }

    private func makeURL() -> URL? {
        let base = joinedURL(endpoint, "")
        let path = "/openai/deployments/\(deployment)/chat/completions?api-version=\(apiVersion)"
        return URL(string: base + path)
    }
}
