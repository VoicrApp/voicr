import Foundation
import Combine
import VoicrIntelligence

/// The app's single seam to the AI layer.
///
/// Every feature that needs text rewritten goes through here: dictation
/// polishing and Option+Space corrections. That keeps the "is AI configured?"
/// question in exactly one place — `isConfigured` drives the disabled states
/// across Rules, Corrections and the Default Prompt, so those surfaces can't
/// disagree with reality.
///
/// Not configured is a legitimate state, not a broken one: dictation still
/// transcribes and pastes raw text.
@MainActor
final class AIEngine: ObservableObject {
    static let shared = AIEngine()

    /// Whether a usable AI engine is configured right now.
    ///
    /// A snapshot, not a guarantee — a configured engine can still fail at request
    /// time (Ollama stopped, key revoked, guardrail refusal, Apple Intelligence
    /// switched off), so every call site must degrade rather than lose the user's
    /// text.
    @Published private(set) var isConfigured = false

    /// The configured engine's display name, for status rows ("On-Device · ready").
    @Published private(set) var activeEngineName: String?

    /// Whether the configured engine sends text off the Mac. Drives the privacy
    /// copy — the honest answer differs per engine and must not be blurred.
    @Published private(set) var sendsTextOffDevice = false

    private var provider: LLMProvider?

    private init() {
        refresh()
    }

    /// Re-resolves the provider from stored settings. Called after onboarding or
    /// Settings changes anything, so dependent UI updates immediately.
    func refresh() {
        let settings = AISettings.shared
        guard let vendor = settings.vendor else {
            apply(provider: nil, vendor: nil)
            return
        }
        let resolved = LLM.currentProvider(
            savedVendor: vendor,
            apiKey: settings.apiKey(for: vendor),
            fieldValues: settings.fieldValues(for: vendor)
        )
        apply(provider: resolved, vendor: vendor)
    }

    private func apply(provider: LLMProvider?, vendor: LLMVendor?) {
        self.provider = provider
        let configured = provider != nil
        if isConfigured != configured { isConfigured = configured }
        let name = configured ? vendor?.displayName : nil
        if activeEngineName != name { activeEngineName = name }
        let offDevice = configured && (vendor?.sendsTextOffDevice ?? false)
        if sendsTextOffDevice != offDevice { sendsTextOffDevice = offDevice }
        Log.ai.info("""
            AIEngine: configured=\(configured, privacy: .public) \
            vendor=\(vendor?.rawValue ?? "none", privacy: .public)
            """)
    }

    // MARK: - Rewriting

    /// Rewrites `text` according to `instruction` (a user rule, the default
    /// prompt, or a correction's prompt).
    ///
    /// - Throws: `AIEngineError.notConfigured` when no engine is set up, or
    ///   `.requestFailed` / `.refused` when the request fails. Callers must never
    ///   let a throw here lose the user's words.
    func rewrite(text: String, instruction: String) async throws -> String {
        try await request(
            text: text,
            systemPrompt: Self.systemPrompt(for: instruction)
        )
    }

    /// Applies one of the user's Option+Space corrections. Correction requests
    /// use a dedicated system prompt so every provider receives the mandatory
    /// output-only contract, regardless of the editable correction instruction.
    func correct(text: String, instruction: String) async throws -> String {
        try await request(
            text: text,
            systemPrompt: Self.correctionSystemPrompt(for: instruction)
        )
    }

    private func request(text: String, systemPrompt: String) async throws -> String {
        guard let provider else { throw AIEngineError.notConfigured }
        do {
            return try await provider.adapter.request(
                systemPrompt: systemPrompt,
                userMessage: text
            )
        } catch let error as LLMGenerationError {
            throw Self.mapped(error)
        } catch {
            throw AIEngineError.requestFailed(error.localizedDescription)
        }
    }

    /// Verifies the configured engine actually answers. Backs the Test buttons in
    /// onboarding and Settings.
    func testConnection() async -> ConnectionTest? {
        guard let provider else { return nil }
        return await provider.adapter.testConnection()
    }

    /// Tests a vendor that isn't the active one yet — the promote-on-success flow
    /// in onboarding and Settings ("Test & Use").
    ///
    /// Every outcome is logged at `notice`, which the unified log keeps on disk.
    /// A failed test is the only thing standing between a saved key and the
    /// engine switching, so "I added my key and nothing changed" must be
    /// answerable from `log show` after the fact.
    func testConnection(vendor: LLMVendor) async -> ConnectionTest {
        let settings = AISettings.shared
        guard let candidate = vendor.provider(
            apiKey: settings.apiKey(for: vendor),
            fieldValues: settings.fieldValues(for: vendor)
        ) else {
            // Why it didn't resolve depends on the path. On-device has no fields at
            // all, so "fill in the fields" would be nonsense there — the real reason
            // is that Apple Intelligence is off, ineligible, or still preparing.
            if vendor == .appleIntelligence, let reason = AppleIntelligenceAdapter.unavailability() {
                Self.logTest(vendor, outcome: "unavailable(\(reason))")
                return .providerError(AppleIntelligenceCopy.message(for: reason))
            }
            // A cloud vendor lands here when its stored fields are blank — including
            // a key the Keychain didn't keep, while the field on screen still shows it.
            Self.logTest(vendor, outcome: "incompleteConfiguration")
            return .providerError(String(localized: "ai_missing_configuration"))
        }
        let result = await candidate.adapter.testConnection()
        Self.logTest(vendor, outcome: String(describing: result))
        return result
    }

    /// Vendor and outcome only. Credentials never reach a `ConnectionTest`: the
    /// responses that can echo a key (401/403, key-related 400s) map to
    /// `.invalidCredentials`, which carries no provider text.
    private static func logTest(_ vendor: LLMVendor, outcome: String) {
        Log.ai.notice("""
            AI test: vendor=\(vendor.rawValue, privacy: .public) \
            result=\(outcome, privacy: .public)
            """)
    }

    // MARK: - Prompting

    /// Wraps the user's instruction in the constraints every rewrite needs.
    ///
    /// The output is pasted straight into whatever the user was typing in, so the
    /// model must return *only* the rewritten text: no preamble, no explanation, no
    /// quotes, no markdown fence. Without this, weaker local models happily answer
    /// with "Sure! Here's your polished text:".
    static func systemPrompt(for instruction: String) -> String {
        """
        You rewrite dictated text. Follow this instruction: \(instruction)

        Rules:
        - Reply with the rewritten text only. No preamble, no commentary, no quotes, no code fences.
        - Keep the original language. Never translate.
        - Preserve the speaker's meaning and intent. Do not add facts or invent details.
        - If the text needs no changes, return it unchanged.
        """
    }

    static let correctionOutputInstruction = "You MUST return only corrected text and nothing else."

    /// Kept separate from dictation polishing because corrections operate on
    /// selected text and have a stricter output contract. The mandatory rule is
    /// deliberately placed after the editable instruction so it remains the
    /// final authority even if a saved correction asks for commentary.
    static func correctionSystemPrompt(for instruction: String) -> String {
        """
        \(systemPrompt(for: instruction))

        \(correctionOutputInstruction)
        """
    }

    private static func mapped(_ error: LLMGenerationError) -> AIEngineError {
        switch error {
        case .invalidCredentials:
            return .requestFailed(String(localized: "ai_invalid_credentials"))
        case .modelUnavailable:
            return .requestFailed(String(localized: "ai_model_unavailable"))
        case .rateLimited:
            return .requestFailed(String(localized: "ai_rate_limited"))
        case .insufficientCredit:
            return .requestFailed(String(localized: "ai_insufficient_credit"))
        case .network(let message), .providerError(let message):
            // Apple Intelligence surfaces guardrail refusals as provider errors.
            return message.lowercased().contains("declined") ? .refused : .requestFailed(message)
        case .empty:
            return .requestFailed(String(localized: "ai_empty_response"))
        case .misconfigured(let message):
            return .requestFailed(message)
        }
    }
}

enum AIEngineError: LocalizedError, Equatable {
    /// No AI engine is set up. Not an error to show as a failure — the caller falls
    /// back to the raw transcript, or shows a setup CTA.
    case notConfigured

    /// The engine was configured but the request failed.
    case requestFailed(String)

    /// The engine refused to process the text (Apple Intelligence guardrails).
    case refused

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return String(localized: "ai_not_configured")
        case .requestFailed(let message):
            return message
        case .refused:
            return String(localized: "ai_request_refused")
        }
    }
}
