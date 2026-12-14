import SwiftUI
import VoicrIntelligence

/// Launches the official Ollama menu-bar app when it is installed. Voicr does
/// not spawn or own `ollama serve`; the Ollama app remains responsible for its
/// daemon lifecycle, updates, and shutdown behavior.
@MainActor
enum OllamaApplication {
    static let bundleIdentifier = "com.electron.ollama"

    static var installedURL: URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
    }

    static var isInstalled: Bool { installedURL != nil }

    static func start() async -> Bool {
        guard let installedURL else {
            Log.ai.notice("Ollama start requested, but the application is not installed")
            return false
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        do {
            _ = try await NSWorkspace.shared.openApplication(
                at: installedURL,
                configuration: configuration
            )
            Log.ai.info("Ollama application launch requested")
            return true
        } catch {
            Log.ai.error("Could not start Ollama: \(error)")
            return false
        }
    }
}

/// Testable lifecycle state for the Ollama pane. The UI can disappear and be
/// rebuilt while its sheet changes tabs, so probe/start behavior lives in one
/// observable owner instead of being encoded in button-local Tasks.
@MainActor
final class OllamaRecoveryModel: ObservableObject {
    typealias ProbeAction = @MainActor () async -> OllamaService.Status
    typealias StartAction = @MainActor () async -> Bool
    typealias InstallationCheck = @MainActor () -> Bool

    @Published private(set) var status: OllamaService.Status?
    @Published private(set) var isProbing = false
    @Published private(set) var isStarting = false
    @Published private(set) var isApplicationInstalled: Bool

    private let probeAction: ProbeAction
    private let startAction: StartAction
    private let installationCheck: InstallationCheck
    private let recoveryAttempts: Int
    private let recoveryDelay: Duration

    init(
        recoveryAttempts: Int = 20,
        recoveryDelay: Duration = .milliseconds(500),
        installationCheck: @escaping InstallationCheck = { OllamaApplication.isInstalled },
        probeAction: @escaping ProbeAction = { await OllamaService.probe() },
        startAction: @escaping StartAction = { await OllamaApplication.start() }
    ) {
        self.recoveryAttempts = recoveryAttempts
        self.recoveryDelay = recoveryDelay
        self.installationCheck = installationCheck
        self.probeAction = probeAction
        self.startAction = startAction
        isApplicationInstalled = installationCheck()
    }

    /// Re-checks both installation and daemon state. This is the action behind
    /// Retry and the foreground/while-visible refresh hooks.
    func refresh() async {
        guard !isProbing else { return }
        isProbing = true
        let installedBeforeProbe = installationCheck()
        if isApplicationInstalled != installedBeforeProbe {
            isApplicationInstalled = installedBeforeProbe
        }
        let result = await probeAction()
        if status != result { status = result }
        let installedAfterProbe = installationCheck()
        if isApplicationInstalled != installedAfterProbe {
            isApplicationInstalled = installedAfterProbe
        }
        isProbing = false
    }

    /// Starts the installed Ollama app and waits up to ten seconds for its local
    /// API. The bounded loop leaves Start and Retry enabled again on failure.
    func startAndRecover() async {
        guard !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        guard await startAction() else {
            await refresh()
            return
        }

        let attempts = max(1, recoveryAttempts)
        for attempt in 0..<attempts {
            await refresh()
            if case .ready = status { return }
            guard attempt < attempts - 1 else { return }
            do {
                try await Task.sleep(for: recoveryDelay)
            } catch {
                return
            }
        }
    }
}

/// The Ollama configure layout: probe the local daemon, pick from what's already
/// pulled.
///
/// Three states, all of which the user can act on: not running, running with no
/// models, running with models. No API key (unauthenticated localhost) and no
/// consent gate — nothing leaves the Mac.
struct OllamaPane: View {
    @Binding var testResult: ConnectionTest?
    @Binding var isTesting: Bool

    @ObservedObject private var aiSettings = AISettings.shared
    @ObservedObject private var aiEngine = AIEngine.shared

    @StateObject private var recovery = OllamaRecoveryModel()

    private var isActive: Bool {
        aiSettings.vendor == .ollama && aiEngine.isConfigured
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch recovery.status {
            case nil:
                probingRow
            case .notDetected:
                notDetected
            case .ready(let models) where models.isEmpty:
                noModels
            case .ready(let models):
                modelPicker(models)
            }

            Color.clear.frame(height: 18)

            OnboardingBullet(text: String(localized: "ai_ollama_privacy_note"), isEmphasised: true)
        }
        // Poll only while this pane is visible. A localhost tags request every
        // two seconds is cheap and means recovery never depends on changing tabs
        // or relaunching Voicr.
        .task {
            while !Task.isCancelled {
                await refresh()
                do {
                    try await Task.sleep(for: .seconds(2))
                } catch {
                    return
                }
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: NSApplication.didBecomeActiveNotification
            )
        ) { _ in
            Task { await refresh() }
        }
    }

    private var probingRow: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(String(localized: "ai_ollama_looking"))
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    private var notDetected: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingWarningRow(message: String(localized: "ai_ollama_not_running"))
            HStack(spacing: 12) {
                if recovery.isApplicationInstalled {
                    Button {
                        Task {
                            let previous = recovery.status
                            await recovery.startAndRecover()
                            reconcile(previousStatus: previous)
                        }
                    } label: {
                        HStack(spacing: 7) {
                            if recovery.isStarting {
                                ProgressView().controlSize(.small)
                            }
                            Text(String(localized: "ai_ollama_start"))
                        }
                    }
                    .disabled(recovery.isStarting)
                    .controlSize(.large)
                    .buttonStyle(.borderedProminent)
                } else {
                    Button(String(localized: "ai_ollama_download")) {
                        if let url = URL(string: "https://ollama.com/download") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .controlSize(.large)
                    .buttonStyle(.borderedProminent)
                }
                retryButton
                if recovery.isProbing && !recovery.isStarting {
                    ProgressView().controlSize(.small)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var noModels: some View {
        VStack(alignment: .leading, spacing: 14) {
            OnboardingWarningRow(message: String(localized: "ai_ollama_no_models"))
            // Ollama has no "pull a model" API we can drive without choosing one for
            // the user, so show the command rather than guessing.
            Text(verbatim: "ollama pull qwen3.5")
                .font(.system(size: 13, design: .monospaced))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
            retryButton
        }
    }

    private func modelPicker(_ models: [OllamaModel]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingFieldLabel(text: String(localized: "ai_ollama_model_label"))

            Color.clear.frame(height: 8)

            Picker("", selection: Binding(
                get: { aiSettings.ollamaModel.isEmpty ? (models.first?.name ?? "") : aiSettings.ollamaModel },
                set: { aiSettings.ollamaModel = $0 }
            )) {
                ForEach(models) { model in
                    Text(verbatim: label(for: model)).tag(model.name)
                }
            }
            .labelsHidden()
            .controlSize(.large)
            // Leading, not stretched — see the note in CloudProviderPane.
            .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear.frame(height: 14)

            if let selected = selectedModel(from: models), isWeak(selected) {
                OnboardingWarningRow(message: String(localized: "ai_ollama_small_model_warning"))
            } else {
                OnboardingInfoRow(message: String(localized: "ai_ollama_quality_note"))
            }

            Color.clear.frame(height: 20)

            HStack(spacing: 12) {
                if isActive {
                    Label(String(localized: "ai_in_use"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.green)
                    Button(String(localized: "ai_test_again")) { activate(models: models) }
                        .controlSize(.large)
                        .disabled(isTesting)
                } else {
                    Button(String(localized: "ai_test_and_use")) { activate(models: models) }
                        .controlSize(.large)
                        .buttonStyle(.borderedProminent)
                        .disabled(isTesting)
                }
                // Ollama can be running and still fail the request — a stopped model,
                // a pull half-finished. Without this the button appeared to do nothing.
                if let testResult, !isTesting {
                    ConnectionTestPill(result: testResult)
                }
                if isTesting {
                    ProgressView().controlSize(.small)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var retryButton: some View {
        Button(String(localized: "ai_ollama_retry")) {
            Task { await refresh() }
        }
        .controlSize(.large)
        .disabled(recovery.isProbing || recovery.isStarting)
    }

    /// "qwen3:32b — 32.8B · 20 GB"
    private func label(for model: OllamaModel) -> String {
        var parts: [String] = []
        if let size = model.parameterSizeText { parts.append(size) }
        if let bytes = model.sizeBytes {
            parts.append(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
        }
        guard !parts.isEmpty else { return model.name }
        return "\(model.name) — \(parts.joined(separator: "  ·  "))"
    }

    private func selectedModel(from models: [OllamaModel]) -> OllamaModel? {
        let name = aiSettings.ollamaModel.isEmpty ? models.first?.name : aiSettings.ollamaModel
        return models.first { $0.name == name }
    }

    /// Small models rewrite noticeably worse; warn rather than block — it's the
    /// user's machine and their call.
    private func isWeak(_ model: OllamaModel) -> Bool {
        guard let billions = model.parameterBillions else { return false }
        return billions < OllamaService.weakModelThresholdBillions
    }

    private func refresh() async {
        let previous = recovery.status
        await recovery.refresh()
        reconcile(previousStatus: previous)
    }

    private func reconcile(previousStatus: OllamaService.Status?) {
        guard case .ready(let models) = recovery.status else { return }

        // A previous connection failure no longer describes the recovered daemon.
        if previousStatus != recovery.status {
            testResult = nil
        }

        // Adopt the largest model when there is no selection, or when a removed
        // model was persisted while Ollama was unavailable.
        let selectedStillExists = models.contains { $0.name == aiSettings.ollamaModel }
        if (!selectedStillExists || aiSettings.ollamaModel.isEmpty), let first = models.first {
            aiSettings.ollamaModel = first.name
        }
    }

    private func activate(models: [OllamaModel]) {
        if aiSettings.ollamaModel.isEmpty, let first = models.first {
            aiSettings.ollamaModel = first.name
        }
        isTesting = true
        testResult = nil
        Task {
            let result = await AIEngine.shared.testConnection(vendor: .ollama)
            if result == .ok {
                aiSettings.vendor = .ollama
            }
            testResult = result
            isTesting = false
        }
    }
}
