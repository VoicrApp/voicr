import Foundation

/// A configured AI provider — one ready-to-call model behind one type:
///
///     guard let provider = LLM.currentProvider(...) else { return }
///     let summary = try await provider.adapter.request(systemPrompt: ..., userMessage: ...)
///
/// The app uses a single model for everything (summary, polish, chat) — there's
/// no Fast/Best tier split. The factory layer (`LLMVendor.provider(...)` or
/// `LLM.currentProvider(...)`) resolves the concrete adapter and hands back this
/// structure, so consumers never see the wire format, API key, or vendor.
public struct LLMProvider: Sendable {
    /// The vendor adapter wrapped in `ReasoningStrippingAdapter` (that decision):
    /// every response is scrubbed of inline `<think>` chain-of-thought before
    /// any consumer sees it, regardless of vendor.
    public let adapter: any LLMAdapter

    public init(adapter: any LLMAdapter) {
        self.adapter = ReasoningStrippingAdapter(wrapped: adapter)
    }
}
