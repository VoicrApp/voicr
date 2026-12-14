import Foundation

/// One configured, ready-to-call LLM endpoint. Each `LLMAdapter` holds the
/// credentials + model ID for a specific vendor — no extra args needed when
/// calling it.
///
/// The polisher (§8.2) and summary path (§8.4) consume `LLMAdapter`s via
/// `LLMProvider.adapter` — they don't see the wire format, the API key, or
/// which vendor is underneath.
public protocol LLMAdapter: Sendable {
    /// Issue one non-streaming generation call.
    func request(systemPrompt: String, userMessage: String) async throws -> String

    /// Cheap probe used during onboarding / Settings to verify the
    /// credentials + model are valid.
    func testConnection() async -> ConnectionTest
}
