import Foundation

/// HTTP plumbing for Ollama's **native** API (`/api/chat`, `/api/tags`).
///
/// Deliberately not the OpenAI-compatible `/v1` layer: that layer cannot raise
/// Ollama's ~4k default context window, so long transcripts silently truncate
/// into garbage output (that decision). The native chat endpoint accepts
/// `options.num_ctx` per request, which this wire always sets.
enum OllamaWire {
    /// GET /api/tags — instant when Ollama is running, connection-refused when
    /// it isn't. Short timeout so the "not detected" state appears quickly.
    static func buildTagsRequest(baseURL: String) -> URLRequest? {
        guard let url = validatedEndpointURL(baseURL, "/api/tags") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 5
        return request
    }

    /// POST /api/chat — non-streaming, temperature 0, explicit `num_ctx`.
    /// No auth header: Ollama is unauthenticated localhost.
    ///
    /// `think` is Ollama's top-level reasoning toggle: `false` skips the
    /// reasoning phase on thinking models and is documented safe on
    /// non-thinking models; `nil` omits the field so the model's default
    /// behavior stands (that decision).
    static func buildChatRequest(
        baseURL: String,
        modelID: String,
        systemPrompt: String,
        userMessage: String,
        numCtx: Int,
        timeout: TimeInterval,
        think: Bool? = nil
    ) throws -> URLRequest {
        guard let url = validatedEndpointURL(baseURL, "/api/chat") else {
            throw LLMGenerationError.network("Invalid base URL")
        }

        var httpRequest = URLRequest(url: url)
        httpRequest.httpMethod = "POST"
        httpRequest.timeoutInterval = timeout
        httpRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "model": modelID,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userMessage],
            ],
            "stream": false,
            "options": [
                // Temperature 0 nudges deterministic, faithful edits — same
                // rationale as the cloud wires.
                "temperature": 0,
                "num_ctx": numCtx,
            ],
        ]
        if let think {
            body["think"] = think
        }
        httpRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        return httpRequest
    }

    /// Pulls the assistant message out of a native chat response:
    /// `{ message: { content: "…" } }`.
    static func extractContent(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message = object["message"] as? [String: Any],
              let content = message["content"] as? String
        else { return nil }
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Parses `/api/tags`: `{ models: [{ name, size, details: { parameter_size } }] }`.
    /// Returns nil for malformed JSON; an empty array is a valid "no models" answer.
    static func parseTags(_ data: Data) -> [OllamaModel]? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = object["models"] as? [[String: Any]]
        else { return nil }

        return models.compactMap { entry in
            guard let name = entry["name"] as? String, !name.isEmpty else { return nil }
            let details = entry["details"] as? [String: Any]
            let parameterText = details?["parameter_size"] as? String
            return OllamaModel(
                name: name,
                parameterSizeText: parameterText,
                parameterBillions: parameterText.flatMap(parseParameterBillions),
                sizeBytes: (entry["size"] as? NSNumber)?.int64Value
            )
        }
    }

    /// "32.8B" → 32.8, "675M" → 0.675. Nil for anything else.
    static func parseParameterBillions(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if trimmed.hasSuffix("B"), let value = Double(trimmed.dropLast()) {
            return value
        }
        if trimmed.hasSuffix("M"), let value = Double(trimmed.dropLast()) {
            return value / 1000
        }
        return nil
    }

    /// Context window for one generation: enough for the whole prompt plus
    /// output headroom, rounded up to a 4k step so KV-cache sizing stays sane,
    /// clamped to [8k, 32k]. Token estimate is chars/3 — deliberately generous;
    /// over-allocating costs RAM, under-allocating silently truncates.
    static func recommendedNumCtx(promptCharacters: Int) -> Int {
        let estimatedTokens = promptCharacters / 3 + 2048
        let step = 4096
        let rounded = ((estimatedTokens + step - 1) / step) * step
        return min(32_768, max(8192, rounded))
    }
}
