import Foundation

/// Joins a base URL and path, tolerating a trailing slash on the base.
func joinedURL(_ base: String, _ path: String) -> String {
    var trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
    while trimmed.hasSuffix("/") { trimmed.removeLast() }
    return trimmed + path
}

/// Builds an endpoint URL from a (possibly user-supplied) base + path, and
/// validates it: it must be a well-formed `http(s)` URL with a real host, and
/// plain `http` is allowed ONLY to a local host. This stops a mistyped or
/// hostile custom base URL (`http://some-remote/...`) from receiving the user's
/// API key in cleartext over the network. Returns nil on anything invalid; the
/// caller maps that to a "bad base URL" error.
func validatedEndpointURL(_ base: String, _ path: String) -> URL? {
    guard let url = URL(string: joinedURL(base, path)),
          let scheme = url.scheme?.lowercased(),
          let host = url.host, !host.isEmpty
    else { return nil }
    switch scheme {
    case "https":
        return url
    case "http":
        // Loopback / *.local only — never send credentials to a remote host
        // over cleartext.
        let isLocal = host == "localhost" || host == "127.0.0.1" || host == "::1" || host.hasSuffix(".local")
        return isLocal ? url : nil
    default:
        return nil
    }
}

/// Sends a probe request and maps the response to a `ConnectionTest`.
func sendProbe(_ request: URLRequest) async -> ConnectionTest {
    do {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            return .network("Unexpected response")
        }
        return mapProbeStatus(http.statusCode, body: data)
    } catch {
        return .network(error.localizedDescription)
    }
}

/// Runs a generation request and returns the (status, body) tuple. Throws
/// `LLMGenerationError` for transport failures so adapters share one error
/// mapping surface.
func sendGeneration(_ request: URLRequest) async throws -> (Int, Data) {
    do {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw LLMGenerationError.network("Unexpected response")
        }
        return (http.statusCode, data)
    } catch let error as LLMGenerationError {
        throw error
    } catch {
        throw LLMGenerationError.network(error.localizedDescription)
    }
}

/// Maps a non-2xx HTTP status to the matching `LLMGenerationError`. Mirrors
/// the probe-status mapping but throws instead of returning.
func mapGenerationStatus(_ status: Int, body: Data) -> LLMGenerationError {
    switch status {
    case 401, 403: return .invalidCredentials
    case 402: return .insufficientCredit
    case 404: return .modelUnavailable
    case 429: return isOutOfCredit(body) ? .insufficientCredit : .rateLimited
    case 400:
        let message = extractErrorMessage(body)
        if let lowered = message?.lowercased(),
           lowered.contains("api key") || lowered.contains("api_key")
            || lowered.contains("credential") || lowered.contains("unauthor") {
            return .invalidCredentials
        }
        return .providerError(message ?? "HTTP 400")
    default:
        return .providerError(extractErrorMessage(body) ?? "HTTP \(status)")
    }
}

/// Maps a probe HTTP status to a `ConnectionTest`. Mirrors
/// `mapGenerationStatus` but returns instead of throwing; kept as a separate
/// surface because the success case (`200..<300 → .ok`) is unique to probes.
func mapProbeStatus(_ status: Int, body: Data) -> ConnectionTest {
    switch status {
    case 200..<300:
        return .ok
    case 401, 403:
        return .invalidCredentials
    case 402:
        return .insufficientCredit
    case 404:
        return .modelUnavailable
    case 429:
        return isOutOfCredit(body) ? .insufficientCredit : .rateLimited
    case 400:
        let message = extractErrorMessage(body)
        if let lowered = message?.lowercased(),
           lowered.contains("api key") || lowered.contains("api_key")
            || lowered.contains("credential") || lowered.contains("unauthor") {
            return .invalidCredentials
        }
        return .providerError(message ?? "HTTP 400")
    default:
        return .providerError(extractErrorMessage(body) ?? "HTTP \(status)")
    }
}

/// Whether a 429 is a billing problem rather than rate limiting.
///
/// OpenAI answers a key whose account has no credit (a brand-new account with
/// no billing set up included) with 429 and `insufficient_quota`. Reported as
/// rate limiting it reads "try again shortly", which never works — and it kept
/// the old engine live with no hint why.
func isOutOfCredit(_ data: Data) -> Bool {
    guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let error = object["error"] as? [String: Any]
    else { return false }
    return [error["code"], error["type"]].contains { ($0 as? String) == "insufficient_quota" }
}

/// Pulls a human-readable message out of the common provider error shapes.
func extractErrorMessage(_ data: Data) -> String? {
    guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return nil
    }
    if let error = object["error"] as? [String: Any], let message = error["message"] as? String {
        return message
    }
    if let error = object["error"] as? String {
        return error
    }
    if let message = object["message"] as? String {
        return message
    }
    return nil
}
