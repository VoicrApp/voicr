import Foundation
import Testing
@testable import VoicrIntelligence

/// Voicr pastes model output straight into whatever the user was typing in, so
/// reasoning leakage isn't a cosmetic issue — a `<think>` block would land in their
/// document. These are the tests that stop that.
@Suite("ReasoningHygiene")
struct ReasoningHygieneTests {

    @Test("Keeps only the answer after a closed think block")
    func stripsClosedThinkBlock() {
        let raw = "<think>The user wants shorter prose.</think>Ship it today."
        #expect(ReasoningHygiene.strip(raw) == "Ship it today.")
    }

    @Test("Uses the last close tag when a model emits several")
    func usesLastCloseTag() {
        let raw = "<think>a</think>draft<think>b</think>Final answer."
        #expect(ReasoningHygiene.strip(raw) == "Final answer.")
    }

    @Test("An unclosed think block yields empty — the model never produced an answer")
    func unclosedThinkYieldsEmpty() {
        // Returning the reasoning here would paste the model's internal monologue
        // into the user's document, so empty (and the resulting .empty error) is the
        // only safe outcome.
        #expect(ReasoningHygiene.strip("<think>still reasoning and out of budget").isEmpty)
    }

    @Test("Plain text passes through, trimmed")
    func plainTextPassesThrough() {
        #expect(ReasoningHygiene.strip("  Ship it.  ") == "Ship it.")
    }

    @Test("Text that merely mentions thinking is untouched")
    func doesNotEatOrdinaryWords() {
        #expect(ReasoningHygiene.strip("I think we should ship.") == "I think we should ship.")
    }
}

@Suite("HTTP status mapping")
struct StatusMappingTests {

    @Test("Auth failures map to invalid credentials", arguments: [401, 403])
    func authFailures(status: Int) {
        #expect(mapProbeStatus(status, body: Data()) == .invalidCredentials)
        #expect(mapGenerationStatus(status, body: Data()) == .invalidCredentials)
    }

    @Test("404 means the model, not the endpoint, is wrong")
    func notFoundIsModel() {
        #expect(mapProbeStatus(404, body: Data()) == .modelUnavailable)
        #expect(mapGenerationStatus(404, body: Data()) == .modelUnavailable)
    }

    @Test("429 is rate limiting, and the credentials are still valid")
    func rateLimited() {
        #expect(mapProbeStatus(429, body: Data()) == .rateLimited)
        #expect(mapGenerationStatus(429, body: Data()) == .rateLimited)
    }

    /// OpenAI's shape for an account with no credit. Reported as rate limiting, the
    /// user was told to try again shortly and their new key never became the engine.
    @Test("OpenAI's insufficient_quota 429 is a billing problem, not rate limiting")
    func insufficientQuotaIsBilling() {
        let body = Data(#"""
            {"error":{"message":"You exceeded your current quota, please check your plan and billing details.",\#
            "type":"insufficient_quota","param":null,"code":"insufficient_quota"}}
            """#.utf8)
        #expect(mapProbeStatus(429, body: body) == .insufficientCredit)
        #expect(mapGenerationStatus(429, body: body) == .insufficientCredit)
    }

    @Test("A 429 for request rate stays rate limiting")
    func requestRate429StaysRateLimited() {
        let body = Data(#"{"error":{"message":"Rate limit reached","type":"requests","code":"rate_limit_exceeded"}}"#.utf8)
        #expect(mapProbeStatus(429, body: body) == .rateLimited)
        #expect(mapGenerationStatus(429, body: body) == .rateLimited)
    }

    @Test("402 Payment Required is a billing problem")
    func paymentRequiredIsBilling() {
        let body = Data(#"{"error":{"message":"Insufficient Balance"}}"#.utf8)
        #expect(mapProbeStatus(402, body: body) == .insufficientCredit)
        #expect(mapGenerationStatus(402, body: body) == .insufficientCredit)
    }

    @Test("No credit isn't retried — another attempt can't help")
    func insufficientCreditNotRetried() {
        #expect(!RetryingAdapter.isRetryable(.insufficientCredit))
        #expect(RetryingAdapter.isRetryable(.rateLimited))
    }

    @Test("A 400 that complains about the API key is reported as a credential problem")
    func badRequestAboutKey() {
        let body = Data(#"{"error":{"message":"Incorrect API key provided"}}"#.utf8)
        #expect(mapProbeStatus(400, body: body) == .invalidCredentials)
        #expect(mapGenerationStatus(400, body: body) == .invalidCredentials)
    }

    @Test("Other 400s surface the provider's own message")
    func badRequestPassesMessage() {
        let body = Data(#"{"error":{"message":"context length exceeded"}}"#.utf8)
        #expect(mapProbeStatus(400, body: body) == .providerError("context length exceeded"))
    }

    @Test("2xx is only a success for probes")
    func successIsProbeOnly() {
        #expect(mapProbeStatus(200, body: Data()) == .ok)
    }

    @Test("Error messages are extracted from the common provider shapes")
    func errorShapes() {
        #expect(extractErrorMessage(Data(#"{"error":{"message":"nested"}}"#.utf8)) == "nested")
        #expect(extractErrorMessage(Data(#"{"error":"flat"}"#.utf8)) == "flat")
        #expect(extractErrorMessage(Data(#"{"message":"top"}"#.utf8)) == "top")
        #expect(extractErrorMessage(Data("not json".utf8)) == nil)
    }
}

@Suite("Endpoint validation")
struct EndpointValidationTests {

    @Test("HTTPS endpoints are accepted")
    func httpsAccepted() {
        #expect(validatedEndpointURL("https://api.example.com", "/v1/chat") != nil)
    }

    /// A custom base URL is user-entered, and it receives their API key. Plain HTTP
    /// to a remote host would put that key on the wire in cleartext.
    @Test("Cleartext HTTP is refused for remote hosts")
    func httpRefusedRemotely() {
        #expect(validatedEndpointURL("http://api.example.com", "/v1/chat") == nil)
    }

    @Test("Cleartext HTTP is allowed only on the loopback / local network", arguments: [
        "http://localhost:11434",
        "http://127.0.0.1:8080",
        "http://mac.local:1234",
    ])
    func httpAllowedLocally(base: String) {
        #expect(validatedEndpointURL(base, "/v1/chat") != nil)
    }

    @Test("Nonsense and non-HTTP schemes are refused", arguments: [
        "", "not a url", "ftp://example.com", "file:///etc/passwd",
    ])
    func garbageRefused(base: String) {
        #expect(validatedEndpointURL(base, "/v1/chat") == nil)
    }

    @Test("A trailing slash on the base URL doesn't produce a double slash")
    func trailingSlashTolerated() {
        #expect(joinedURL("https://api.example.com/", "/v1/chat") == "https://api.example.com/v1/chat")
        #expect(joinedURL("https://api.example.com///", "/v1/chat") == "https://api.example.com/v1/chat")
    }
}

@Suite("AppleIntelligenceAdapter")
struct AppleIntelligenceAdapterTests {

    @Test("Availability and the OS gate agree")
    func availabilityMatchesOSGate() {
        if !AppleIntelligenceAdapter.isSupportedOnThisMac {
            #expect(AppleIntelligenceAdapter.unavailability() == .needsMacOS26)
            #expect(!AppleIntelligenceAdapter.isAvailable)
        }
    }

    @Test("Guardrail refusals are described as a refusal, not a crash or a blank")
    func describesGuardrailRefusal() {
        struct Refusal: Error, CustomStringConvertible {
            var description: String { "LanguageModelSession.GenerationError.guardrailViolation" }
        }
        #expect(AppleIntelligenceAdapter.describe(Refusal()).contains("declined"))
    }

    @Test("Context overflow is described as a length problem")
    func describesContextOverflow() {
        struct Overflow: Error, CustomStringConvertible {
            var description: String { "exceededContextWindowSize" }
        }
        #expect(AppleIntelligenceAdapter.describe(Overflow()).contains("too long"))
    }

    @Test("An unknown error still produces a non-empty message")
    func describesUnknownError() {
        struct Mystery: Error {}
        #expect(!AppleIntelligenceAdapter.describe(Mystery()).isEmpty)
    }

    @Test("Every unavailability reason has an explanation")
    func everyReasonExplained() {
        let reasons: [AppleIntelligenceAdapter.Unavailability] = [
            .needsMacOS26, .deviceNotEligible, .notEnabled, .modelNotReady, .other("boom"),
        ]
        for reason in reasons {
            #expect(!AppleIntelligenceAdapter.description(for: reason).isEmpty)
        }
    }

    /// "Still downloading" is a wait-and-retry state, unlike the others.
    @Test("A not-ready model maps to modelUnavailable")
    func notReadyMapsToModelUnavailable() {
        #expect(AppleIntelligenceAdapter.connectionTest(for: .modelNotReady) == .modelUnavailable)
    }
}
