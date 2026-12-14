import Foundation

/// How a request should trade quality against latency (that decision).
///
/// Set at adapter construction by the resolution seams — the polisher builds
/// `.lowLatency` adapters, summary and chat build `.quality` — so the
/// `LLMAdapter` call surface stays unchanged.
public enum GenerationProfile: Sendable, Equatable {
    /// Summary, action items, chat: the provider's default reasoning behavior
    /// stands — whatever the user's chosen model does best.
    case quality

    /// Live polish: runs every few seconds during recording, so reasoning is
    /// disabled or minimized — but only on vendors where the control is
    /// deterministic and documented-safe (hardcoded branded models, or
    /// parameters the provider ignores gracefully). Vendors with user-entered
    /// model IDs get no request-side change (unknown models risk a 400).
    case lowLatency
}

/// Output hygiene shared by every provider path (that decision): no artifact may
/// ever contain chain-of-thought. Most providers return reasoning in separate
/// fields our extractors never read, but open models served raw (aggregators,
/// custom endpoints, local runtimes) can emit inline `<think>` blocks.
public enum ReasoningHygiene {
    /// Keeps only the answer: text after the last `</think>` wins; an
    /// opened-but-never-closed think block means the model burned its budget
    /// reasoning and no answer exists — returns empty so callers surface the
    /// empty-response error.
    public static func strip(_ text: String) -> String {
        if let close = text.range(of: "</think>", options: .backwards) {
            return String(text[close.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if text.contains("<think>") {
            return ""
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Wraps every adapter `LLMProvider` hands out, applying `ReasoningHygiene`
/// to each response. Centralized here so no adapter (or future vendor) can
/// forget it.
struct ReasoningStrippingAdapter: LLMAdapter {
    let wrapped: any LLMAdapter

    func request(systemPrompt: String, userMessage: String) async throws -> String {
        let raw = try await wrapped.request(systemPrompt: systemPrompt, userMessage: userMessage)
        let stripped = ReasoningHygiene.strip(raw)
        guard !stripped.isEmpty else { throw LLMGenerationError.empty }
        return stripped
    }

    func testConnection() async -> ConnectionTest {
        await wrapped.testConnection()
    }
}
