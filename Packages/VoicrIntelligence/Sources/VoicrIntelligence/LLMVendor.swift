import Foundation

/// Every AI engine the user can pick.
///
/// Voicr 3.0 groups them into three panes (see `pane`):
///
/// - **On-Device** — Apple Intelligence. No key, no download, nothing leaves the
///   Mac. macOS 26 only.
/// - **Ollama** — a locally running Ollama daemon, model chosen from what the
///   user has already pulled.
/// - **Cloud** — the user's own provider key.
///
/// When nothing is configured, `LLM.currentProvider` returns `nil` and every
/// AI-dependent feature (polishing, rules, corrections, Language Tutor) shows its
/// "set up an AI engine" state. That is a supported state, not a broken one:
/// dictation still transcribes and pastes.
///
/// Raw values are persisted, so they must stay stable across builds.
public enum LLMVendor: String, CaseIterable, Identifiable, Sendable {
    // On-device
    case appleIntelligence

    // Local daemon
    case ollama

    // Cloud — branded, single API key
    case anthropic
    case openAI
    case gemini
    case xai
    case groq
    case deepseek
    case mistral

    // Cloud — key plus a user-supplied model id
    case openRouter
    case fireworks
    case together

    // Cloud — self-hosted / enterprise endpoints
    case bedrock
    case azureOpenAI
    case customOpenAI
    case customAnthropic

    public var id: String { rawValue }

    // MARK: - Panes

    /// Which Settings/onboarding pane this vendor belongs to.
    public enum Pane: String, CaseIterable, Sendable {
        case onDevice
        case ollama
        case cloud
    }

    public var pane: Pane {
        switch self {
        case .appleIntelligence: .onDevice
        case .ollama: .ollama
        default: .cloud
        }
    }

    /// The vendors offered in the Cloud pane's picker, in display order.
    public static var cloudVendors: [LLMVendor] {
        allCases.filter { $0.pane == .cloud }
    }

    /// Whether text leaves the Mac when this vendor is used. Drives the privacy
    /// copy in Settings — the honest answer differs per pane, and Voicr's whole
    /// pitch depends on not blurring it.
    public var sendsTextOffDevice: Bool {
        switch pane {
        case .onDevice, .ollama: false
        case .cloud: true
        }
    }

    // MARK: - UI metadata

    public var displayName: String {
        switch self {
        case .appleIntelligence: AppleIntelligenceAdapter.displayName
        case .ollama: OllamaAdapter.displayName
        case .anthropic: AnthropicAdapter.displayName
        case .openAI: OpenAIAdapter.displayName
        case .gemini: GeminiAdapter.displayName
        case .xai: XAIAdapter.displayName
        case .groq: GroqAdapter.displayName
        case .deepseek: DeepSeekAdapter.displayName
        case .mistral: MistralAdapter.displayName
        case .openRouter: OpenRouterAdapter.displayName
        case .fireworks: FireworksAdapter.displayName
        case .together: TogetherAdapter.displayName
        case .bedrock: BedrockAdapter.displayName
        case .azureOpenAI: AzureOpenAIAdapter.displayName
        case .customOpenAI: CustomOpenAIAdapter.displayName
        case .customAnthropic: CustomAnthropicAdapter.displayName
        }
    }

    public var taglineKey: LocalizedStringResource {
        switch self {
        case .appleIntelligence: AppleIntelligenceAdapter.taglineKey
        case .ollama: OllamaAdapter.taglineKey
        case .anthropic: AnthropicAdapter.taglineKey
        case .openAI: OpenAIAdapter.taglineKey
        case .gemini: GeminiAdapter.taglineKey
        case .xai: XAIAdapter.taglineKey
        case .groq: GroqAdapter.taglineKey
        case .deepseek: DeepSeekAdapter.taglineKey
        case .mistral: MistralAdapter.taglineKey
        case .openRouter: OpenRouterAdapter.taglineKey
        case .fireworks: FireworksAdapter.taglineKey
        case .together: TogetherAdapter.taglineKey
        case .bedrock: BedrockAdapter.taglineKey
        case .azureOpenAI: AzureOpenAIAdapter.taglineKey
        case .customOpenAI: CustomOpenAIAdapter.taglineKey
        case .customAnthropic: CustomAnthropicAdapter.taglineKey
        }
    }

    /// Credential / config inputs this vendor needs. Settings and onboarding
    /// render these generically.
    public var fields: [LLMField] {
        switch self {
        // The On-Device and Ollama panes render their own UI (an availability
        // check and a model picker); neither has credentials to collect.
        case .appleIntelligence: []
        case .ollama: []
        case .anthropic: AnthropicAdapter.fields
        case .openAI: OpenAIAdapter.fields
        case .gemini: GeminiAdapter.fields
        case .xai: XAIAdapter.fields
        case .groq: GroqAdapter.fields
        case .deepseek: DeepSeekAdapter.fields
        case .mistral: MistralAdapter.fields
        case .openRouter: OpenRouterAdapter.fields
        case .fireworks: FireworksAdapter.fields
        case .together: TogetherAdapter.fields
        case .bedrock: BedrockAdapter.fields
        case .azureOpenAI: AzureOpenAIAdapter.fields
        case .customOpenAI: CustomOpenAIAdapter.fields
        case .customAnthropic: CustomAnthropicAdapter.fields
        }
    }

    public var isRecommended: Bool {
        switch self {
        case .appleIntelligence: AppleIntelligenceAdapter.isRecommended
        case .ollama: OllamaAdapter.isRecommended
        case .anthropic: AnthropicAdapter.isRecommended
        case .openAI: OpenAIAdapter.isRecommended
        case .gemini: GeminiAdapter.isRecommended
        case .xai: XAIAdapter.isRecommended
        case .groq: GroqAdapter.isRecommended
        case .deepseek: DeepSeekAdapter.isRecommended
        case .mistral: MistralAdapter.isRecommended
        case .openRouter: OpenRouterAdapter.isRecommended
        case .fireworks: FireworksAdapter.isRecommended
        case .together: TogetherAdapter.isRecommended
        case .bedrock: BedrockAdapter.isRecommended
        case .azureOpenAI: AzureOpenAIAdapter.isRecommended
        case .customOpenAI: CustomOpenAIAdapter.isRecommended
        case .customAnthropic: CustomAnthropicAdapter.isRecommended
        }
    }

    /// Branded vendors have a single `apiKey` field and a hardcoded model.
    /// Everything else collects extra fields, including a model id — those
    /// catalogs are too large or rotate too often to hardcode.
    public var isBranded: Bool {
        switch self {
        case .anthropic, .openAI, .gemini, .xai, .groq, .deepseek, .mistral: true
        case .openRouter, .fireworks, .together, .appleIntelligence, .ollama,
             .bedrock, .azureOpenAI, .customOpenAI, .customAnthropic: false
        }
    }

    /// A branded vendor's hardcoded default model id, for display. `nil` when the
    /// user supplies their own.
    public var brandedModel: String? {
        switch self {
        case .anthropic: AnthropicAdapter.defaultModelID
        case .openAI: OpenAIAdapter.defaultModelID
        case .gemini: GeminiAdapter.defaultModelID
        case .xai: XAIAdapter.defaultModelID
        case .groq: GroqAdapter.defaultModelID
        case .deepseek: DeepSeekAdapter.defaultModelID
        case .mistral: MistralAdapter.defaultModelID
        case .openRouter, .fireworks, .together, .appleIntelligence, .ollama,
             .bedrock, .azureOpenAI, .customOpenAI, .customAnthropic: nil
        }
    }

    /// Whether this vendor can run on this Mac at all. Apple Intelligence needs
    /// macOS 26; everything else is reachable anywhere.
    public var isSupportedOnThisMac: Bool {
        switch self {
        case .appleIntelligence: AppleIntelligenceAdapter.isSupportedOnThisMac
        default: true
        }
    }

    // MARK: - Provider builder

    /// Builds a configured `LLMProvider` from stored credentials. Returns `nil`
    /// when a required field is blank — which resolution treats as "AI off".
    ///
    /// `profile` shapes reasoning per call site. Voicr uses `.lowLatency`
    /// everywhere: every request sits between the user releasing a key and text
    /// appearing in their document, so no call site can afford a reasoning pass.
    public func provider(
        apiKey: String,
        fieldValues: [String: String] = [:],
        profile: GenerationProfile = .lowLatency
    ) -> LLMProvider? {
        // Trim branded keys here so a pasted key with a trailing newline never
        // reaches a `Bearer <key>\n` header (Foundation rejects such a header,
        // which surfaces as a misleading 401). Free-text vendors run `nonEmpty`,
        // which trims too.
        let brandedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .appleIntelligence:
            return AppleIntelligenceAdapter.provider()

        case .ollama:
            // No key — just the picked model (stored in UserDefaults, not the
            // Keychain; a model name isn't a secret).
            guard let model = nonEmpty(fieldValues["model"]) else { return nil }
            return OllamaAdapter.provider(modelID: model, profile: profile)

        case .anthropic:
            guard !brandedKey.isEmpty else { return nil }
            return AnthropicAdapter.provider(apiKey: brandedKey, profile: profile)

        case .openAI:
            guard !brandedKey.isEmpty else { return nil }
            return OpenAIAdapter.provider(apiKey: brandedKey, profile: profile)

        case .gemini:
            guard !brandedKey.isEmpty else { return nil }
            return GeminiAdapter.provider(apiKey: brandedKey, profile: profile)

        case .xai:
            guard !brandedKey.isEmpty else { return nil }
            return XAIAdapter.provider(apiKey: brandedKey, profile: profile)

        case .groq:
            guard !brandedKey.isEmpty else { return nil }
            return GroqAdapter.provider(apiKey: brandedKey, profile: profile)

        case .deepseek:
            guard !brandedKey.isEmpty else { return nil }
            return DeepSeekAdapter.provider(apiKey: brandedKey, profile: profile)

        case .mistral:
            guard !brandedKey.isEmpty else { return nil }
            return MistralAdapter.provider(apiKey: brandedKey, profile: profile)

        case .openRouter:
            guard let key = nonEmpty(fieldValues["apiKey"]),
                  let model = nonEmpty(fieldValues["model"])
            else { return nil }
            return OpenRouterAdapter.provider(apiKey: key, modelID: model, profile: profile)

        case .fireworks:
            guard let key = nonEmpty(fieldValues["apiKey"]),
                  let model = nonEmpty(fieldValues["model"])
            else { return nil }
            return FireworksAdapter.provider(apiKey: key, modelID: model)

        case .together:
            guard let key = nonEmpty(fieldValues["apiKey"]),
                  let model = nonEmpty(fieldValues["model"])
            else { return nil }
            return TogetherAdapter.provider(apiKey: key, modelID: model)

        case .bedrock:
            guard let region = nonEmpty(fieldValues["region"]),
                  let accessKeyID = nonEmpty(fieldValues["accessKeyID"]),
                  let secret = nonEmpty(fieldValues["secretAccessKey"]),
                  let model = nonEmpty(fieldValues["modelID"])
            else { return nil }
            return BedrockAdapter.provider(
                region: region,
                accessKeyID: accessKeyID,
                secretAccessKey: secret,
                modelID: model
            )

        case .azureOpenAI:
            guard let endpoint = nonEmpty(fieldValues["endpoint"]),
                  let apiVersion = nonEmpty(fieldValues["apiVersion"]),
                  let key = nonEmpty(fieldValues["apiKey"]),
                  let deployment = nonEmpty(fieldValues["deployment"])
            else { return nil }
            return AzureOpenAIAdapter.provider(
                endpoint: endpoint,
                apiVersion: apiVersion,
                apiKey: key,
                deployment: deployment
            )

        case .customOpenAI:
            guard let baseURL = nonEmpty(fieldValues["baseURL"]),
                  let key = nonEmpty(fieldValues["apiKey"]),
                  let model = nonEmpty(fieldValues["model"])
            else { return nil }
            return CustomOpenAIAdapter.provider(
                baseURL: baseURL,
                apiKey: key,
                modelID: model
            )

        case .customAnthropic:
            guard let baseURL = nonEmpty(fieldValues["baseURL"]),
                  let key = nonEmpty(fieldValues["apiKey"]),
                  let model = nonEmpty(fieldValues["model"])
            else { return nil }
            return CustomAnthropicAdapter.provider(
                baseURL: baseURL,
                apiKey: key,
                modelID: model
            )
        }
    }

    private func nonEmpty(_ value: String?) -> String? {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
