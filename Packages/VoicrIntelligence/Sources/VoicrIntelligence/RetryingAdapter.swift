import Foundation

/// An `LLMAdapter` decorator that retries transient failures with exponential
/// backoff. Wrap any adapter:
///
///     let resilient = RetryingAdapter(wrapping: provider.adapter)
///
/// Retries `.rateLimited` (429), `.network`, and `.providerError` (5xx and
/// other transient server errors). Does **not** retry deterministic failures —
/// `.invalidCredentials`, `.insufficientCredit`, `.modelUnavailable`,
/// `.misconfigured`, `.empty` — where another attempt can't help.
///
/// It also records the last failure so a caller whose generator swallows errors
/// into a fallback (the summary generators do, by design) can still tell a real
/// provider outage from a genuinely empty result and surface a banner — read
/// ``hadFailure`` / ``lastFailure`` after the run.
public actor RetryingAdapter: LLMAdapter {
    private let wrapped: any LLMAdapter
    private let maxAttempts: Int
    private let baseDelay: Duration

    /// The error from the most recent fully-exhausted `request` (all attempts
    /// failed), or `nil` after any success. Carries the message for a banner.
    public private(set) var lastFailure: LLMGenerationError?

    /// Latches `true` on the first fully-exhausted failure and never auto-clears
    /// — so a caller that makes several requests through this adapter (the
    /// summary pipeline does) can tell whether *any* stage failed, even if a
    /// later request succeeded and reset ``lastFailure``. Create a fresh adapter
    /// per logical run (the summary path does) to scope it.
    public private(set) var hadFailure = false

    public init(
        wrapping: any LLMAdapter,
        maxAttempts: Int = 3,
        baseDelay: Duration = .seconds(2)
    ) {
        self.wrapped = wrapping
        self.maxAttempts = max(1, maxAttempts)
        self.baseDelay = baseDelay
    }

    public nonisolated func testConnection() async -> ConnectionTest {
        await wrapped.testConnection()
    }

    public func request(systemPrompt: String, userMessage: String) async throws -> String {
        for attempt in 1...maxAttempts {
            do {
                let result = try await wrapped.request(systemPrompt: systemPrompt, userMessage: userMessage)
                lastFailure = nil
                return result
            } catch let error as LLMGenerationError {
                // Throw on the final attempt or a non-retryable error.
                guard Self.isRetryable(error), attempt < maxAttempts else {
                    lastFailure = error
                    hadFailure = true
                    throw error
                }
                // Exponential backoff: base, 2×base, 4×base, … Cancellation
                // during the sleep aborts the retry loop.
                try await Task.sleep(for: baseDelay * (1 << (attempt - 1)))
            }
        }
        // Unreachable: the loop either returns or throws on the last attempt.
        throw LLMGenerationError.providerError("retry loop exited unexpectedly")
    }

    /// Transient failures worth another attempt. Deterministic ones (bad
    /// credentials, unknown model, blank key, empty body) are not retried.
    static func isRetryable(_ error: LLMGenerationError) -> Bool {
        switch error {
        case .rateLimited, .network, .providerError:
            return true
        case .invalidCredentials, .insufficientCredit, .modelUnavailable, .misconfigured, .empty:
            return false
        }
    }
}
