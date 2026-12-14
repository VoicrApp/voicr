import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple Intelligence — the on-device system language model (macOS 26+).
///
/// The only zero-setup AI path: no key, no download, and **no text leaves the
/// Mac**. That makes it the easiest private engine wherever it's available, and
/// the one that lets Voicr claim local-only processing honestly. It is not marked
/// as the universal quality recommendation: more capable models can do better on
/// complex or multilingual rewrites.
///
/// Three things about this model shape the code below:
///
/// 1. **It can be unavailable at runtime** even on macOS 26 — the device may not
///    be eligible, the user may not have turned Apple Intelligence on, or the
///    assets may still be downloading. Availability is checked before every
///    resolution, not once at launch.
/// 2. **It has a small context window** (a few thousand tokens). That's ample for
///    dictation, but a two-minute monologue plus a long rule prompt can exceed it,
///    so oversized input is rejected up front with a typed error rather than
///    failing deep inside the framework.
/// 3. **It has content guardrails** that can refuse input — including ordinary
///    dictation about medical, legal or otherwise blunt subject matter. A refusal
///    is mapped to a normal error so the caller pastes the raw transcript. Losing
///    the user's words because a safety filter fired would be unacceptable.
public struct AppleIntelligenceAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "Apple Intelligence"
    /// Private and zero-setup, but not the universal quality recommendation.
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_appleIntelligence"
    /// No credentials — the On-Device pane shows an availability state instead.
    public static let fields: [LLMField] = []

    /// Rough ceiling on input size. The system model's context is a few thousand
    /// tokens; at ~4 characters per token this leaves generous headroom for the
    /// response. Deliberately conservative — being turned away here costs the user
    /// nothing (they get their raw transcript), while overflowing the window
    /// wastes seconds before failing.
    static let maximumInputCharacters = 6_000

    // MARK: - Availability

    /// Whether this Mac runs a macOS that has the framework at all.
    public static var isSupportedOnThisMac: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) { return true }
        #endif
        return false
    }

    /// Why Apple Intelligence can't be used right now, or `nil` when it can.
    ///
    /// Distinguishes the reasons because each has a different fix, and a generic
    /// "unavailable" would leave the user with nothing to act on.
    public enum Unavailability: Sendable, Equatable {
        /// This macOS doesn't have the framework.
        case needsMacOS26
        /// The Mac itself isn't eligible for Apple Intelligence.
        case deviceNotEligible
        /// Eligible, but the user hasn't enabled Apple Intelligence in System Settings.
        case notEnabled
        /// Enabled, but the model assets aren't ready yet (still downloading).
        case modelNotReady
        /// Available but unusable for a reason the framework didn't classify.
        case other(String)
    }

    public static func unavailability() -> Unavailability? {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { return .needsMacOS26 }
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(.deviceNotEligible):
            return .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled):
            return .notEnabled
        case .unavailable(.modelNotReady):
            return .modelNotReady
        case .unavailable(let reason):
            return .other(String(describing: reason))
        }
        #else
        return .needsMacOS26
        #endif
    }

    public static var isAvailable: Bool {
        unavailability() == nil
    }

    // MARK: - Provider factory

    /// `nil` until the model is actually usable — resolution treats an
    /// unavailable on-device model the same as a missing API key: AI is off.
    public static func provider() -> LLMProvider? {
        guard isAvailable else { return nil }
        return LLMProvider(adapter: AppleIntelligenceAdapter())
    }

    public init() {}

    // MARK: - LLMAdapter

    public func testConnection() async -> ConnectionTest {
        if let reason = Self.unavailability() {
            return Self.connectionTest(for: reason)
        }
        // One real (tiny) generation: availability says the model exists, this
        // proves it answers on this machine.
        do {
            _ = try await generate(
                systemPrompt: "Reply with OK.",
                userMessage: "Hi"
            )
            return .ok
        } catch let error as LLMGenerationError {
            switch error {
            case .providerError(let message), .network(let message):
                return .providerError(message)
            case .empty:
                return .providerError("The on-device model returned nothing")
            default:
                return .providerError(String(describing: error))
            }
        } catch {
            return .providerError(error.localizedDescription)
        }
    }

    public func request(systemPrompt: String, userMessage: String) async throws -> String {
        if let reason = Self.unavailability() {
            throw LLMGenerationError.misconfigured(Self.description(for: reason))
        }
        guard systemPrompt.count + userMessage.count <= Self.maximumInputCharacters else {
            throw LLMGenerationError.providerError(
                "This dictation is too long for the on-device model"
            )
        }
        return try await generate(systemPrompt: systemPrompt, userMessage: userMessage)
    }

    // MARK: - Generation

    private func generate(systemPrompt: String, userMessage: String) async throws -> String {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else {
            throw LLMGenerationError.misconfigured(Self.description(for: .needsMacOS26))
        }
        let session = LanguageModelSession(instructions: systemPrompt)
        do {
            let response = try await session.respond(to: userMessage)
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw LLMGenerationError.empty }
            return text
        } catch let error as LLMGenerationError {
            throw error
        } catch {
            // Guardrail refusals and context overflows both land here. The caller
            // treats any throw as "keep the raw transcript", so the distinction
            // only matters for the message.
            throw LLMGenerationError.providerError(Self.describe(error))
        }
        #else
        throw LLMGenerationError.misconfigured(Self.description(for: .needsMacOS26))
        #endif
    }

    /// Turns a framework error into something a user can act on. `LanguageModelSession`
    /// errors are matched by their generated description rather than by case,
    /// so a new error kind degrades to its own description instead of failing to
    /// compile.
    static func describe(_ error: Error) -> String {
        let raw = String(describing: error).lowercased()
        if raw.contains("guardrail") || raw.contains("safety") {
            return "Apple Intelligence declined to rewrite this text"
        }
        if raw.contains("exceededcontextwindowsize") || raw.contains("context window") {
            return "This dictation is too long for the on-device model"
        }
        if raw.contains("assetsunavailable") || raw.contains("unavailable") {
            return "Apple Intelligence isn't available right now"
        }
        let message = error.localizedDescription
        return message.isEmpty ? "On-device generation failed" : message
    }

    static func connectionTest(for reason: Unavailability) -> ConnectionTest {
        switch reason {
        case .modelNotReady:
            return .modelUnavailable
        default:
            return .providerError(description(for: reason))
        }
    }

    /// English fallbacks used inside the package. The app maps
    /// `Unavailability` to localized copy for anything user-facing; these keep the
    /// package free of the string catalog while still logging something useful.
    static func description(for reason: Unavailability) -> String {
        switch reason {
        case .needsMacOS26:
            return "Apple Intelligence requires macOS 26 or newer"
        case .deviceNotEligible:
            return "This Mac doesn't support Apple Intelligence"
        case .notEnabled:
            return "Turn on Apple Intelligence in System Settings"
        case .modelNotReady:
            return "Apple Intelligence is still preparing its model"
        case .other(let detail):
            return detail
        }
    }
}
