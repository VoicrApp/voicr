import Foundation
import Testing
@testable import VoicrIntelligence

@Suite("LLMVendor")
struct LLMVendorTests {

    @Test("Every vendor lands in exactly one of the three panes")
    func panesPartitionVendors() {
        let onDevice = LLMVendor.allCases.filter { $0.pane == .onDevice }
        let ollama = LLMVendor.allCases.filter { $0.pane == .ollama }
        let cloud = LLMVendor.allCases.filter { $0.pane == .cloud }

        #expect(onDevice == [.appleIntelligence])
        #expect(ollama == [.ollama])
        #expect(cloud.count == LLMVendor.allCases.count - 2)
        #expect(LLMVendor.cloudVendors == cloud)
    }

    /// The privacy claim in the UI reads off this, so it must never drift.
    @Test("Only cloud vendors send text off the Mac")
    func offDeviceClassification() {
        #expect(!LLMVendor.appleIntelligence.sendsTextOffDevice)
        #expect(!LLMVendor.ollama.sendsTextOffDevice)
        for vendor in LLMVendor.cloudVendors {
            #expect(vendor.sendsTextOffDevice, "\(vendor.rawValue) should be marked off-device")
        }
    }

    @Test("Raw values are stable identifiers, not display names")
    func rawValuesAreStable() {
        #expect(LLMVendor.appleIntelligence.rawValue == "appleIntelligence")
        #expect(LLMVendor.ollama.rawValue == "ollama")
        #expect(LLMVendor.anthropic.rawValue == "anthropic")
        #expect(LLMVendor(rawValue: "appleIntelligence") == .appleIntelligence)
        // A vendor that no longer exists must decode to nil, not trap.
        #expect(LLMVendor(rawValue: "meetingMemoServer") == nil)
        #expect(LLMVendor(rawValue: "mlx") == nil)
    }

    @Test("Every vendor has a display name and a tagline")
    func metadataIsComplete() {
        for vendor in LLMVendor.allCases {
            #expect(!vendor.displayName.isEmpty)
            #expect(!String(localized: vendor.taglineKey).isEmpty)
        }
    }

    @Test("Apple Intelligence is private convenience, not a universal quality recommendation")
    func recommendationDoesNotOverstateOnDeviceQuality() {
        #expect(!LLMVendor.appleIntelligence.isRecommended)
        #expect(LLMVendor.openAI.isRecommended)
    }

    @Test("Branded vendors have one secret field and a hardcoded model")
    func brandedShape() {
        for vendor in LLMVendor.allCases where vendor.isBranded {
            #expect(vendor.fields.count == 1, "\(vendor.rawValue)")
            #expect(vendor.fields.first?.id == "apiKey")
            #expect(vendor.fields.first?.isSecret == true)
            #expect(vendor.brandedModel != nil, "\(vendor.rawValue) should pin a model")
        }
    }

    @Test("Free-text vendors ask for a model and don't pin one")
    func freeTextShape() {
        for vendor in [LLMVendor.openRouter, .fireworks, .together, .customOpenAI, .customAnthropic] {
            #expect(vendor.brandedModel == nil)
            let ids = vendor.fields.map(\.id)
            #expect(ids.contains("model"), "\(vendor.rawValue) should collect a model id")
        }
    }

    @Test("The local panes collect no credentials")
    func localPanesHaveNoFields() {
        #expect(LLMVendor.appleIntelligence.fields.isEmpty)
        #expect(LLMVendor.ollama.fields.isEmpty)
    }

    @Test("Any field marked secret is a real secret, never a model id or region")
    func secretsAreActuallySecret() {
        let nonSecretIDs: Set<String> = ["model", "modelID", "region", "baseURL", "endpoint", "apiVersion", "deployment"]
        for vendor in LLMVendor.allCases {
            for field in vendor.fields where field.isSecret {
                #expect(!nonSecretIDs.contains(field.id), "\(vendor.rawValue).\(field.id)")
            }
        }
    }
}

@Suite("LLMVendor.provider resolution")
struct ProviderResolutionTests {

    @Test("A blank key never resolves — that's what keeps AI 'off' rather than broken")
    func blankKeyDoesNotResolve() {
        for vendor in LLMVendor.allCases where vendor.isBranded {
            #expect(vendor.provider(apiKey: "") == nil, "\(vendor.rawValue)")
            #expect(vendor.provider(apiKey: "   ") == nil, "\(vendor.rawValue)")
            #expect(vendor.provider(apiKey: "\n") == nil, "\(vendor.rawValue)")
        }
    }

    @Test("A branded vendor resolves with just a key")
    func brandedResolves() {
        #expect(LLMVendor.anthropic.provider(apiKey: "sk-test") != nil)
        #expect(LLMVendor.openAI.provider(apiKey: "sk-test") != nil)
    }

    @Test("Free-text vendors need both key and model")
    func freeTextNeedsBoth() {
        #expect(LLMVendor.openRouter.provider(apiKey: "", fieldValues: ["apiKey": "k"]) == nil)
        #expect(LLMVendor.openRouter.provider(apiKey: "", fieldValues: ["model": "m"]) == nil)
        #expect(LLMVendor.openRouter.provider(
            apiKey: "", fieldValues: ["apiKey": "k", "model": "m"]
        ) != nil)
    }

    @Test("Whitespace-only field values count as missing")
    func whitespaceFieldsAreMissing() {
        #expect(LLMVendor.customOpenAI.provider(
            apiKey: "",
            fieldValues: ["baseURL": " ", "apiKey": "k", "model": "m"]
        ) == nil)
    }

    @Test("Ollama needs a picked model")
    func ollamaNeedsModel() {
        #expect(LLMVendor.ollama.provider(apiKey: "") == nil)
        #expect(LLMVendor.ollama.provider(apiKey: "", fieldValues: ["model": "qwen3"]) != nil)
    }

    @Test("Bedrock needs all four values")
    func bedrockNeedsEverything() {
        var values = ["region": "us-east-1", "accessKeyID": "a", "secretAccessKey": "s", "modelID": "m"]
        #expect(LLMVendor.bedrock.provider(apiKey: "", fieldValues: values) != nil)
        for key in values.keys {
            var partial = values
            partial[key] = ""
            #expect(LLMVendor.bedrock.provider(apiKey: "", fieldValues: partial) == nil, "missing \(key)")
        }
        values["region"] = ""
        #expect(LLMVendor.bedrock.provider(apiKey: "", fieldValues: values) == nil)
    }

    @Test("LLM.currentProvider is nil when no vendor is selected")
    func noVendorMeansNoProvider() {
        #expect(LLM.currentProvider(savedVendor: nil, apiKey: "sk-test", fieldValues: [:]) == nil)
    }

    @Test("Apple Intelligence resolves only when the system model is actually available")
    func appleIntelligenceFollowsAvailability() {
        let provider = LLMVendor.appleIntelligence.provider(apiKey: "")
        #expect((provider != nil) == AppleIntelligenceAdapter.isAvailable)
    }
}
