import Foundation

/// Outcome of a `testConnection` probe.
public enum ConnectionTest: Sendable, Equatable {
    case ok
    case invalidCredentials
    case modelUnavailable
    case rateLimited            // 429 — the credentials are valid
    case insufficientCredit     // 402, or OpenAI's 429 `insufficient_quota` — valid key, no credit
    case network(String)
    case providerError(String)
}

/// Errors thrown out of `LLMAdapter.request` — flattened so the call site
/// can produce one user-facing banner without worrying about which adapter
/// is in use.
public enum LLMGenerationError: Error, Sendable, Equatable {
    case invalidCredentials
    case modelUnavailable
    case rateLimited
    case insufficientCredit     // the account can't pay for requests; retrying never helps
    case network(String)
    case providerError(String)
    case empty                  // 200 OK but the response body had no usable text
    case misconfigured(String)  // missing required field (e.g. blank API key)
}
