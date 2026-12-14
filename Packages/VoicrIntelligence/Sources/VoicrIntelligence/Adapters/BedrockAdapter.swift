import Foundation

/// AWS Bedrock — Converse API, SigV4-signed. Free-text vendor: the user
/// supplies region, credentials, and Fast/Best model IDs.
public struct BedrockAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "AWS Bedrock"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_bedrock"
    public static let fields: [LLMField] = [
        LLMField(id: "region", labelKey: "ai_field_region", isSecret: false),
        LLMField(id: "accessKeyID", labelKey: "ai_field_accessKeyID", isSecret: false),
        LLMField(id: "secretAccessKey", labelKey: "ai_field_secretAccessKey", isSecret: true),
        LLMField(id: "modelID", labelKey: "ai_field_modelID", isSecret: false),
    ]

    // MARK: - Instance config

    let region: String
    let accessKeyID: String
    let secretAccessKey: String
    let modelID: String

    public init(region: String, accessKeyID: String, secretAccessKey: String, modelID: String) {
        self.region = region
        self.accessKeyID = accessKeyID
        self.secretAccessKey = secretAccessKey
        self.modelID = modelID
    }

    // MARK: - Provider factory

    public static func provider(
        region: String,
        accessKeyID: String,
        secretAccessKey: String,
        modelID: String
    ) -> LLMProvider {
        LLMProvider(adapter: BedrockAdapter(region: region, accessKeyID: accessKeyID,
                                            secretAccessKey: secretAccessKey, modelID: modelID))
    }

    // MARK: - LLMAdapter

    public func testConnection() async -> ConnectionTest {
        guard let prepared = prepareRequest(
            body: [
                "messages": [["role": "user", "content": [["text": "Hi"]]]],
                "inferenceConfig": ["maxTokens": 1],
            ],
            timeout: 20
        ) else {
            return .network("Invalid model, region, or credentials")
        }
        return await sendProbe(prepared)
    }

    public func request(systemPrompt: String, userMessage: String) async throws -> String {
        guard let prepared = prepareRequest(
            body: Self.generationBody(systemPrompt: systemPrompt, userMessage: userMessage),
            timeout: 60
        ) else {
            throw LLMGenerationError.network("Invalid model, region, or credentials")
        }

        let (status, data) = try await sendGeneration(prepared)
        if !(200..<300).contains(status) {
            throw mapGenerationStatus(status, body: data)
        }
        guard let text = Self.extractContent(data) else {
            throw LLMGenerationError.empty
        }
        return text
    }

    /// The Converse body for one generation. No `temperature`: current Claude
    /// models on Bedrock reject a non-default value with a 400, and the model
    /// here is the user's choice.
    static func generationBody(systemPrompt: String, userMessage: String) -> [String: Any] {
        [
            "system": [["text": systemPrompt]],
            "messages": [["role": "user", "content": [["text": userMessage]]]],
            "inferenceConfig": ["maxTokens": 2_048],
        ]
    }

    // MARK: - Private

    /// SigV4-signs a Converse request from a JSON body. Returns nil if any
    /// required input (region, model, URL) is invalid. Internal (not private)
    /// so the canonical-path encoding and signing headers are assertable.
    func prepareRequest(body bodyObject: [String: Any], timeout: TimeInterval) -> URLRequest? {
        guard !region.isEmpty else { return nil }

        let host = "bedrock-runtime.\(region).amazonaws.com"
        let encodedModel = modelID
            .addingPercentEncoding(withAllowedCharacters: SigV4Signer.unreservedPathCharacters)
            ?? modelID
        let canonicalPath = "/model/\(encodedModel)/converse"

        guard let url = URL(string: "https://\(host)\(canonicalPath)") else { return nil }
        guard let body = try? JSONSerialization.data(withJSONObject: bodyObject) else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        SigV4Signer.sign(
            &request,
            canonicalPath: canonicalPath,
            body: body,
            region: region,
            service: "bedrock",
            accessKeyID: accessKeyID,
            secretAccessKey: secretAccessKey
        )
        return request
    }

    /// Bedrock Converse: `{ output: { message: { content: [{ text: "…" }] } } }`.
    static func extractContent(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let output = object["output"] as? [String: Any],
              let message = output["message"] as? [String: Any],
              let content = message["content"] as? [[String: Any]]
        else { return nil }

        let texts = content.compactMap { $0["text"] as? String }
        let joined = texts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }
}
