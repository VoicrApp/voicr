import XCTest
import VoicrIntelligence
@testable import Voicr_Desktop

/// `AISettings` decides what goes in the Keychain and what goes in UserDefaults.
/// These tests pin that split — a secret leaking into `UserDefaults` would be a
/// real security regression, and it wouldn't be visible in the UI.
@MainActor
final class AISettingsTests: XCTestCase {

    private var suiteName = ""
    private var defaults: UserDefaults!
    private var settings: AISettings!

    override func setUp() {
        super.setUp()
        suiteName = "voicr.tests.ai.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        settings = AISettings(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    // MARK: - Vendor persistence

    func testNoVendorSelectedByDefault() {
        XCTAssertNil(settings.vendor)
    }

    func testVendorPersistsToDefaults() {
        settings.vendor = .anthropic
        XCTAssertEqual(defaults.string(forKey: "voicr.ai.vendor"), "anthropic")

        let reloaded = AISettings(defaults: defaults)
        XCTAssertEqual(reloaded.vendor, .anthropic)
    }

    func testClearingVendorRemovesTheKey() {
        settings.vendor = .anthropic
        settings.vendor = nil
        XCTAssertNil(defaults.string(forKey: "voicr.ai.vendor"))
    }

    /// Settings copied from another Mac (or a downgrade) can name a vendor this
    /// machine can't run. It must resolve to "no engine", not to a broken one.
    func testUnsupportedStoredVendorIsDropped() {
        defaults.set(LLMVendor.appleIntelligence.rawValue, forKey: "voicr.ai.vendor")
        let reloaded = AISettings(defaults: defaults)
        if LLMVendor.appleIntelligence.isSupportedOnThisMac {
            XCTAssertEqual(reloaded.vendor, .appleIntelligence)
        } else {
            XCTAssertNil(reloaded.vendor)
        }
    }

    func testUnknownStoredVendorIsDropped() {
        defaults.set("mlx", forKey: "voicr.ai.vendor")
        XCTAssertNil(AISettings(defaults: defaults).vendor)
    }

    // MARK: - Field storage split

    func testNonSecretFieldsGoToDefaults() {
        let field = LLMField(id: "model", labelKey: "ai_field_model", isSecret: false)
        settings.setValue("qwen3-max", for: field, vendor: .openRouter)

        XCTAssertEqual(defaults.string(forKey: "voicr.ai.field.openRouter.model"), "qwen3-max")
        XCTAssertEqual(settings.value(for: field, vendor: .openRouter), "qwen3-max")
    }

    func testSecretFieldsNeverTouchDefaults() {
        // A throwaway field id, so the real Keychain write can never overwrite
        // the developer's own OpenRouter key.
        let field = LLMField(id: "test-\(UUID().uuidString)", labelKey: "ai_field_apiKey", isSecret: true)
        defer { settings.setValue("", for: field, vendor: .openRouter) }
        settings.setValue("sk-secret-value", for: field, vendor: .openRouter)
        // The secret must actually land in the Keychain — a store that silently
        // drops it is how cloud keys went unsaved in 3.0–3.2.
        XCTAssertEqual(settings.value(for: field, vendor: .openRouter), "sk-secret-value")

        // The point of the test: no key anywhere in UserDefaults holds the secret.
        let dump = defaults.dictionaryRepresentation()
        for (key, value) in dump {
            if let string = value as? String {
                XCTAssertFalse(
                    string.contains("sk-secret-value"),
                    "secret leaked into UserDefaults under \(key)"
                )
            }
        }
    }

    func testFieldValuesAreScopedPerVendor() {
        let field = LLMField(id: "model", labelKey: "ai_field_model", isSecret: false)
        settings.setValue("model-a", for: field, vendor: .openRouter)
        settings.setValue("model-b", for: field, vendor: .together)

        XCTAssertEqual(settings.value(for: field, vendor: .openRouter), "model-a")
        XCTAssertEqual(settings.value(for: field, vendor: .together), "model-b")
    }

    func testBlankNonSecretValueClearsTheKey() {
        let field = LLMField(id: "model", labelKey: "ai_field_model", isSecret: false)
        settings.setValue("m", for: field, vendor: .openRouter)
        settings.setValue("   ", for: field, vendor: .openRouter)
        XCTAssertNil(defaults.string(forKey: "voicr.ai.field.openRouter.model"))
    }

    func testValuesAreTrimmed() {
        let field = LLMField(id: "model", labelKey: "ai_field_model", isSecret: false)
        settings.setValue("  gpt-x  \n", for: field, vendor: .openRouter)
        XCTAssertEqual(settings.value(for: field, vendor: .openRouter), "gpt-x")
    }

    // MARK: - Correction prompting

    func testCorrectionPromptAlwaysRequiresCorrectedTextOnly() {
        let prompt = AIEngine.correctionSystemPrompt(for: "Fix grammar and spelling.")

        XCTAssertTrue(prompt.contains("Fix grammar and spelling."))
        XCTAssertTrue(prompt.contains(AIEngine.correctionOutputInstruction))
    }

    func testMandatoryCorrectionOutputRuleComesAfterEditableInstruction() throws {
        let editableInstruction = "Explain every change you make."
        let prompt = AIEngine.correctionSystemPrompt(for: editableInstruction)
        let editableRange = try XCTUnwrap(prompt.range(of: editableInstruction))
        let mandatoryRange = try XCTUnwrap(prompt.range(of: AIEngine.correctionOutputInstruction))

        XCTAssertLessThan(editableRange.lowerBound, mandatoryRange.lowerBound)
        XCTAssertEqual(
            prompt.components(separatedBy: AIEngine.correctionOutputInstruction).count - 1,
            1
        )
    }

    // MARK: - Ollama

    func testOllamaModelPersistsAndIsExposedForResolution() {
        settings.ollamaModel = "qwen3:32b"
        XCTAssertEqual(settings.fieldValues(for: .ollama)["model"], "qwen3:32b")
    }

    func testOllamaWithoutAModelIsNotConfigured() {
        settings.ollamaModel = ""
        XCTAssertFalse(settings.isConfigured(.ollama))
    }

    func testOllamaWithAModelIsConfigured() {
        settings.ollamaModel = "qwen3"
        XCTAssertTrue(settings.isConfigured(.ollama))
    }

    func testOllamaRetryRefreshesAStaleFailureToReady() async {
        let model = OllamaModel(
            name: "qwen3:8b",
            parameterSizeText: "8B",
            parameterBillions: 8,
            sizeBytes: 5_000_000_000
        )
        var responses: [OllamaService.Status] = [
            .notDetected,
            .ready([model]),
        ]
        let recovery = OllamaRecoveryModel(
            installationCheck: { true },
            probeAction: { responses.removeFirst() },
            startAction: { false }
        )

        await recovery.refresh()
        XCTAssertEqual(recovery.status, .notDetected)
        await recovery.refresh()
        XCTAssertEqual(recovery.status, .ready([model]))
        XCTAssertFalse(recovery.isProbing)
    }

    func testOllamaStartLaunchesAndPollsUntilDaemonIsReady() async {
        let model = OllamaModel(
            name: "gemma3:12b",
            parameterSizeText: "12B",
            parameterBillions: 12,
            sizeBytes: nil
        )
        var startCalls = 0
        var probeCalls = 0
        let recovery = OllamaRecoveryModel(
            recoveryAttempts: 4,
            recoveryDelay: .zero,
            installationCheck: { true },
            probeAction: {
                probeCalls += 1
                return probeCalls < 3 ? .notDetected : .ready([model])
            },
            startAction: {
                startCalls += 1
                return true
            }
        )

        await recovery.startAndRecover()

        XCTAssertEqual(startCalls, 1)
        XCTAssertEqual(probeCalls, 3)
        XCTAssertEqual(recovery.status, .ready([model]))
        XCTAssertFalse(recovery.isStarting)
    }

    func testOllamaFailedStartReturnsToRetryableState() async {
        let recovery = OllamaRecoveryModel(
            recoveryAttempts: 2,
            recoveryDelay: .zero,
            installationCheck: { true },
            probeAction: { .notDetected },
            startAction: { false }
        )

        await recovery.startAndRecover()

        XCTAssertEqual(recovery.status, .notDetected)
        XCTAssertFalse(recovery.isStarting)
        XCTAssertFalse(recovery.isProbing)
    }

    func testOllamaInstallationIsRecheckedDuringRetry() async {
        var installed = false
        let recovery = OllamaRecoveryModel(
            installationCheck: { installed },
            probeAction: { .notDetected },
            startAction: { false }
        )
        XCTAssertFalse(recovery.isApplicationInstalled)

        installed = true
        await recovery.refresh()

        XCTAssertTrue(recovery.isApplicationInstalled)
    }

    // MARK: - Clearing

    func testClearForgetsNonSecretFieldsAndDeselects() {
        let field = LLMField(id: "model", labelKey: "ai_field_model", isSecret: false)
        settings.setValue("m", for: field, vendor: .openRouter)
        settings.vendor = .openRouter

        settings.clear(.openRouter)

        XCTAssertNil(defaults.string(forKey: "voicr.ai.field.openRouter.model"))
        XCTAssertNil(settings.vendor)
    }

    func testClearingOneVendorLeavesAnotherAlone() {
        let field = LLMField(id: "model", labelKey: "ai_field_model", isSecret: false)
        settings.setValue("keep-me", for: field, vendor: .together)
        settings.setValue("drop-me", for: field, vendor: .openRouter)

        settings.clear(.openRouter)

        XCTAssertEqual(settings.value(for: field, vendor: .together), "keep-me")
    }
}
