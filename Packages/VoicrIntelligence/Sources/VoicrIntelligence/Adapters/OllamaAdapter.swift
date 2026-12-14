import Foundation

/// On-device generation through a locally running Ollama instance (that decision).
///
/// Talks Ollama's native API — see `OllamaWire` for why the OpenAI-compatible
/// layer is deliberately avoided. No API key (unauthenticated localhost), no
/// consent gate (nothing leaves the Mac), and the model comes from a picker of
/// installed models (`OllamaService.probe`), never a free-text field.
public struct OllamaAdapter: LLMAdapter {
    // MARK: - Vendor metadata

    public static let displayName = "Ollama"
    public static let isRecommended = false
    public static let taglineKey: LocalizedStringResource = "ai_tagline_ollama"
    /// Empty on purpose: the On-device pane renders its own model picker;
    /// nothing goes through the generic credential-field loop.
    public static let fields: [LLMField] = []

    // MARK: - Defaults

    public static let baseURL = "http://localhost:11434"

    // MARK: - Instance config

    let modelID: String
    let profile: GenerationProfile

    public init(modelID: String, profile: GenerationProfile = .quality) {
        self.modelID = modelID
        self.profile = profile
    }

    /// `think` for this profile: the polisher skips the reasoning phase
    /// (documented safe on non-thinking models too); quality requests omit
    /// the field so the model's default stands (that decision).
    private var think: Bool? {
        profile == .lowLatency ? false : nil
    }

    // MARK: - Provider factory

    public static func provider(modelID: String, profile: GenerationProfile = .quality) -> LLMProvider {
        LLMProvider(adapter: OllamaAdapter(modelID: modelID, profile: profile))
    }

    // MARK: - LLMAdapter

    public func testConnection() async -> ConnectionTest {
        // Stage 1: is Ollama there at all, and is the model still installed?
        // The tags probe is instant, so a missing daemon or a deleted model
        // fails fast instead of waiting out a chat timeout.
        switch await OllamaService.probe(baseURL: Self.baseURL) {
        case .notDetected:
            return .network("Ollama is not running")
        case .ready(let models):
            let names = Set(models.map(\.name))
            guard names.contains(modelID) || names.contains("\(modelID):latest") else {
                return .modelUnavailable
            }
        }

        // Stage 2: one real (tiny) generation. First use of a model loads its
        // weights into memory, which can take a while for big models — hence
        // the generous timeout.
        guard let request = try? OllamaWire.buildChatRequest(
            baseURL: Self.baseURL,
            modelID: modelID,
            systemPrompt: "Reply with OK.",
            userMessage: "Hi",
            numCtx: 8192,
            timeout: 120,
            think: think
        ) else { return .network("Invalid base URL") }
        return await sendProbe(request)
    }

    public func request(systemPrompt: String, userMessage: String) async throws -> String {
        let httpRequest = try OllamaWire.buildChatRequest(
            baseURL: Self.baseURL,
            modelID: modelID,
            systemPrompt: systemPrompt,
            userMessage: userMessage,
            numCtx: OllamaWire.recommendedNumCtx(
                promptCharacters: systemPrompt.count + userMessage.count
            ),
            // Local generation over a long transcript is legitimately slow;
            // don't let the cloud-tier timeout misreport it as a failure.
            timeout: 300,
            think: think
        )

        let (status, data) = try await sendGeneration(httpRequest)
        if !(200..<300).contains(status) {
            throw mapGenerationStatus(status, body: data)
        }
        guard let text = OllamaWire.extractContent(data) else {
            throw LLMGenerationError.empty
        }
        return text
    }
}
