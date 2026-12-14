import Foundation
import Testing
@testable import VoicrIntelligence

/// Request shapes the providers' current models accept. Each pinned value
/// comes from the vendor's docs; a model swap that forgets the matching
/// request change (a reasoning switch, a dropped sampling parameter) would
/// otherwise surface only as a 400 in a user's dictation, silently replaced
/// by the raw transcript.
@Suite("Request shapes")
struct RequestShapeTests {

    // MARK: - Helpers

    private func json(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func same(_ lhs: [String: Any], _ rhs: [String: Any]) -> Bool {
        NSDictionary(dictionary: lhs).isEqual(to: rhs)
    }

    // MARK: - Hardcoded models

    @Test("Branded vendors pin the current models")
    func brandedModels() {
        #expect(LLMVendor.anthropic.brandedModel == "claude-sonnet-5-5")
        #expect(LLMVendor.openAI.brandedModel == "gpt-6-luna")
        #expect(LLMVendor.gemini.brandedModel == "gemini-3.5-flash-lite")
        #expect(LLMVendor.xai.brandedModel == "grok-4.3")
        #expect(LLMVendor.groq.brandedModel == "openai/gpt-oss-120b")
        #expect(LLMVendor.deepseek.brandedModel == "deepseek-flash")
        #expect(LLMVendor.mistral.brandedModel == "mistral-small-2603")
    }

    // MARK: - Polisher (low latency)

    @Test("The polisher turns reasoning off, or to its floor, on every branded vendor")
    func lowLatencyShaping() {
        #expect(same(
            AnthropicAdapter(apiKey: "k", modelID: AnthropicAdapter.defaultModelID, profile: .lowLatency).extraBody,
            ["thinking": ["type": "between_tools"], "output_config": ["effort": "low"]]
        ))
        #expect(same(
            OpenAIAdapter(apiKey: "k", modelID: OpenAIAdapter.defaultModelID, profile: .lowLatency).extraBody,
            ["reasoning_effort": "none"]
        ))
        #expect(same(
            GroqAdapter(apiKey: "k", modelID: GroqAdapter.defaultModelID, profile: .lowLatency).extraBody,
            ["reasoning_effort": "low", "include_reasoning": false]
        ))
        #expect(same(
            MistralAdapter(apiKey: "k", modelID: MistralAdapter.defaultModelID, profile: .lowLatency).extraBody,
            ["reasoning_effort": "none"]
        ))
        #expect(same(
            DeepSeekAdapter(apiKey: "k", modelID: DeepSeekAdapter.defaultModelID, profile: .lowLatency).extraBody,
            ["thinking": ["type": "disabled"]]
        ))
        #expect(same(
            XAIAdapter(apiKey: "k", modelID: XAIAdapter.defaultModelID, profile: .lowLatency).extraBody,
            ["reasoning_effort": "none"]
        ))
        #expect(same(
            OpenRouterAdapter(apiKey: "k", modelID: "any/model", profile: .lowLatency).extraBody,
            ["reasoning": ["effort": "low", "exclude": true]]
        ))
    }

    @Test("Gemini's polisher asks for the minimal thinking level")
    func geminiLowLatency() throws {
        let request = try GeminiAdapter.buildRequest(
            apiKey: "k", modelID: GeminiAdapter.defaultModelID,
            systemPrompt: "s", userMessage: "u", profile: .lowLatency
        )
        let config = try #require(try json(request)["generationConfig"] as? [String: Any])
        #expect(same(config, ["thinkingConfig": ["thinkingLevel": "minimal"]]))
    }

    @Test("LLMVendor hands the profile to every branded adapter")
    func vendorPassesProfile() throws {
        // `LLMProvider` wraps every adapter in the reasoning-stripping layer.
        func unwrapped(_ vendor: LLMVendor) throws -> any LLMAdapter {
            let provider = try #require(vendor.provider(apiKey: "k", profile: .lowLatency))
            return try #require(provider.adapter as? ReasoningStrippingAdapter).wrapped
        }
        #expect((try unwrapped(.openAI) as? OpenAIAdapter)?.profile == .lowLatency)
        #expect((try unwrapped(.groq) as? GroqAdapter)?.profile == .lowLatency)
        #expect((try unwrapped(.mistral) as? MistralAdapter)?.profile == .lowLatency)
    }

    // MARK: - Quality

    @Test("Quality keeps each provider's default reasoning, except Claude stays thinking-off")
    func qualityShaping() throws {
        // Claude thinking would eat the 2,048-token cap, so it stays off here
        // too, at the default effort.
        #expect(same(
            AnthropicAdapter(apiKey: "k", modelID: AnthropicAdapter.defaultModelID, profile: .quality).extraBody,
            ["thinking": ["type": "between_tools"]]
        ))
        #expect(OpenAIAdapter(apiKey: "k", modelID: OpenAIAdapter.defaultModelID).extraBody.isEmpty)
        #expect(MistralAdapter(apiKey: "k", modelID: MistralAdapter.defaultModelID).extraBody.isEmpty)
        #expect(DeepSeekAdapter(apiKey: "k", modelID: DeepSeekAdapter.defaultModelID).extraBody.isEmpty)
        #expect(XAIAdapter(apiKey: "k", modelID: XAIAdapter.defaultModelID).extraBody.isEmpty)
        #expect(same(
            GroqAdapter(apiKey: "k", modelID: GroqAdapter.defaultModelID).extraBody,
            ["include_reasoning": false]
        ))

        let gemini = try GeminiAdapter.buildRequest(
            apiKey: "k", modelID: GeminiAdapter.defaultModelID,
            systemPrompt: "s", userMessage: "u", profile: .quality
        )
        #expect(try json(gemini)["generationConfig"] == nil)
    }

    // MARK: - No sampling parameters

    @Test("No cloud request sends temperature")
    func noTemperature() throws {
        let chat = try OpenAIChatWire.buildRequest(
            baseURL: "https://example.com/v1", apiKey: "k", modelID: "m",
            systemPrompt: "s", userMessage: "u"
        )
        #expect(try json(chat)["temperature"] == nil)

        let messages = try AnthropicMessagesWire.buildRequest(
            baseURL: "https://example.com", apiKey: "k", modelID: "m",
            systemPrompt: "s", userMessage: "u"
        )
        #expect(try json(messages)["temperature"] == nil)

        for profile in [GenerationProfile.quality, .lowLatency] {
            let gemini = try json(GeminiAdapter.buildRequest(
                apiKey: "k", modelID: "m", systemPrompt: "s", userMessage: "u", profile: profile
            ))
            let config = gemini["generationConfig"] as? [String: Any] ?? [:]
            #expect(config["temperature"] == nil)
        }

        let bedrock = BedrockAdapter.generationBody(systemPrompt: "s", userMessage: "u")
        let inference = try #require(bedrock["inferenceConfig"] as? [String: Any])
        #expect(inference["temperature"] == nil)
        #expect(inference["maxTokens"] as? Int == 2_048)

        #expect(AzureOpenAIAdapter.generationBody(systemPrompt: "s", userMessage: "u")["temperature"] == nil)
    }

    // MARK: - Wire merging and parsing

    @Test("Adapter shaping lands in the Chat Completions body")
    func extraBodyMerges() throws {
        let request = try OpenAIChatWire.buildRequest(
            baseURL: OpenAIAdapter.baseURL, apiKey: "k", modelID: OpenAIAdapter.defaultModelID,
            systemPrompt: "s", userMessage: "u",
            extraBody: OpenAIAdapter(apiKey: "k", modelID: OpenAIAdapter.defaultModelID, profile: .lowLatency).extraBody
        )
        let body = try json(request)
        #expect(body["model"] as? String == "gpt-6-luna")
        #expect(body["reasoning_effort"] as? String == "none")
    }

    @Test("The Anthropic body keeps the prompt-cache breakpoint and the thinking switch")
    func anthropicBody() throws {
        let request = try AnthropicMessagesWire.buildRequest(
            baseURL: AnthropicAdapter.baseURL, apiKey: "k", modelID: AnthropicAdapter.defaultModelID,
            systemPrompt: "s", userMessage: "u",
            extraBody: AnthropicAdapter(apiKey: "k", modelID: AnthropicAdapter.defaultModelID, profile: .lowLatency).extraBody
        )
        let body = try json(request)
        let system = try #require(body["system"] as? [[String: Any]])
        #expect(same(try #require(system.first?["cache_control"] as? [String: Any]), ["type": "ephemeral"]))
        #expect(same(try #require(body["thinking"] as? [String: Any]), ["type": "between_tools"]))
    }

    @Test("Thinking parts in array content never reach the user's document")
    func thinkingPartsDropped() throws {
        let response: [String: Any] = [
            "choices": [[
                "message": [
                    "content": [
                        ["type": "thinking", "thinking": [["type": "text", "text": "Let me think"]]],
                        ["type": "text", "text": "Polished text."],
                    ],
                ],
            ]],
        ]
        let data = try JSONSerialization.data(withJSONObject: response)
        #expect(OpenAIChatWire.extractContent(data) == "Polished text.")
    }
}
