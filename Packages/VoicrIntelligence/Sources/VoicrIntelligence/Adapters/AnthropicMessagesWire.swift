import Foundation

/// Shared HTTP plumbing for adapters that speak the Anthropic Messages API —
/// hosted Anthropic and Custom Anthropic-compatible endpoints. Internal so
/// each per-vendor adapter exposes its own identity.
enum AnthropicMessagesWire {
    /// Anthropic API version pinned per build.
    static let apiVersion = "2023-06-01"

    /// Generous default for one polish chunk (< 1k tokens typically).
    static let maxTokens = 2_048

    static func testConnection(baseURL: String, apiKey: String, modelID: String) async -> ConnectionTest {
        guard let url = validatedEndpointURL(baseURL, "/v1/messages") else {
            return .network("Invalid base URL")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")

        // `max_tokens` is required; 1 keeps the probe cheap.
        let body: [String: Any] = [
            "model": modelID,
            "max_tokens": 1,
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

    /// Builds the generation `URLRequest` (validated URL, headers, JSON body
    /// including the ephemeral prompt-cache breakpoint) without sending it, so
    /// the request shape — and the CLAUDE.md cache_control mandate — is
    /// assertable offline. Throws `.network` if the base URL is invalid.
    static func buildRequest(
        baseURL: String,
        apiKey: String,
        modelID: String,
        systemPrompt: String,
        userMessage: String,
        extraBody: [String: Any] = [:]
    ) throws -> URLRequest {
        guard let url = validatedEndpointURL(baseURL, "/v1/messages") else {
            throw LLMGenerationError.network("Invalid base URL")
        }

        var httpRequest = URLRequest(url: url)
        httpRequest.httpMethod = "POST"
        httpRequest.timeoutInterval = 60
        httpRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        httpRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        httpRequest.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")

        var body: [String: Any] = [
            "model": modelID,
            "max_tokens": maxTokens,
            // Anthropic's `system` is a top-level field, not a message role.
            // Send it as a content block with an ephemeral cache_control
            // breakpoint so the (stable) instructions are prompt-cached across
            // calls (CLAUDE.md mandate). No-op when the prefix is below the
            // model's minimum cacheable size (e.g. a short polish prompt) — it
            // simply isn't cached then — but it pays off on larger prompts.
            "system": [[
                "type": "text",
                "text": systemPrompt,
                "cache_control": ["type": "ephemeral"],
            ]],
            "messages": [["role": "user", "content": userMessage]],
            // No `temperature`: Claude 5.5-generation models return a 400 for
            // any non-default value, and API version 2026-10-21 removes it on
            // every model. Faithfulness comes from the prompt's rules.
        ]
        // Vendor-specific request shaping (that decision) — e.g. the branded
        // Anthropic adapter's thinking and effort settings. Never set for
        // Custom Anthropic-compatible endpoints (unknown models).
        for (key, value) in extraBody {
            body[key] = value
        }
        httpRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        return httpRequest
    }

    /// Anthropic returns `{ content: [{ type: "text", text: "…" }] }`. Join
    /// every text block — tool-use blocks are skipped (the polisher never
    /// requests them).
    static func extractContent(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let blocks = object["content"] as? [[String: Any]]
        else { return nil }

        let texts = blocks.compactMap { block -> String? in
            guard block["type"] as? String == "text",
                  let text = block["text"] as? String else { return nil }
            return text
        }
        let joined = texts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }
}
