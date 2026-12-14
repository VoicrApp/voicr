import Foundation

/// Shared HTTP plumbing for adapters that speak the OpenAI Chat Completions
/// wire format — OpenAI itself, xAI Grok, Groq, DeepSeek, Mistral, the
/// aggregators, and Custom OpenAI-compatible endpoints. Internal so each
/// per-vendor adapter exposes its own identity.
enum OpenAIChatWire {
    static func testConnection(baseURL: String, apiKey: String, modelID: String) async -> ConnectionTest {
        guard let url = validatedEndpointURL(baseURL, "/chat/completions") else {
            return .network("Invalid base URL")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        // No token cap — `max_tokens` vs `max_completion_tokens` differs across
        // OpenAI-compatible hosts; a trivial prompt keeps the response tiny.
        let body: [String: Any] = [
            "model": modelID,
            "messages": [["role": "user", "content": "Hi"]],
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        return await sendProbe(request)
    }

    static func request(
        baseURL: String,
        apiKey: String,
        modelID: String,
        systemPrompt: String,
        userMessage: String,
        extraBody: [String: Any] = [:]
    ) async throws -> String {
        let httpRequest = try buildRequest(
            baseURL: baseURL,
            apiKey: apiKey,
            modelID: modelID,
            systemPrompt: systemPrompt,
            userMessage: userMessage,
            extraBody: extraBody
        )

        let (status, data) = try await sendGeneration(httpRequest)
        if !(200..<300).contains(status) {
            throw mapGenerationStatus(status, body: data)
        }
        guard let text = extractContent(data) else {
            throw LLMGenerationError.empty
        }
        return text
    }

    /// Builds the generation `URLRequest` (validated URL, headers, JSON body)
    /// without sending it, so the per-provider request shape is assertable
    /// offline. Throws `.network` if the base URL is invalid.
    static func buildRequest(
        baseURL: String,
        apiKey: String,
        modelID: String,
        systemPrompt: String,
        userMessage: String,
        extraBody: [String: Any] = [:]
    ) throws -> URLRequest {
        guard let url = validatedEndpointURL(baseURL, "/chat/completions") else {
            throw LLMGenerationError.network("Invalid base URL")
        }

        var httpRequest = URLRequest(url: url)
        httpRequest.httpMethod = "POST"
        httpRequest.timeoutInterval = 60
        httpRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        httpRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        // No sampling parameters. Current reasoning models reject a non-default
        // `temperature` with a 400 (OpenAI's GPT-6 family) or ignore it, and
        // Groq's gpt-oss degrades at 0. Faithfulness comes from the polisher
        // prompt's rules, not from sampling.
        var body: [String: Any] = [
            "model": modelID,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userMessage],
            ],
        ]
        // Vendor-specific request shaping (that decision) — e.g. OpenAI's and
        // xAI's reasoning_effort, DeepSeek's thinking toggle, OpenRouter's
        // reasoning object. Only ever set by adapters whose vendor documents
        // the field.
        for (key, value) in extraBody {
            body[key] = value
        }
        httpRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        return httpRequest
    }

    /// Pulls the assistant message out of an OpenAI / OpenAI-compatible
    /// response: `{ choices: [{ message: { content: "…" } }] }`.
    ///
    /// `content` is usually a plain string, but some OpenAI-compatible hosts
    /// (OpenRouter, vLLM, certain reasoning models) return it as an array of
    /// typed parts (`[{ "type": "text", "text": "…" }]`). Handle both so a valid
    /// 200 from those backends isn't misreported as an empty response.
    static func extractContent(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any]
        else { return nil }

        let text: String
        if let string = message["content"] as? String {
            text = string
        } else if let parts = message["content"] as? [[String: Any]] {
            // Keep only answer text. Reasoning models (e.g. Mistral with
            // reasoning on) put a `type: "thinking"` part first.
            text = parts
                .filter { ($0["type"] as? String ?? "text") == "text" }
                .compactMap { $0["text"] as? String }
                .joined()
        } else {
            return nil
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
