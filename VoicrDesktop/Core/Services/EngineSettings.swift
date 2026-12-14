import Foundation
import Combine
import VoicrTranscription

/// Typed access to the transcription-engine configuration.
///
/// These live in `UserDefaults` rather than the SwiftData `AppSettings` model:
/// they're read from non-main-actor engine code, they aren't user content, and
/// keeping them out of the store means the 2.x → 3.0 upgrade needs no schema
/// migration (History, Notes, Rules, Corrections and Snippets carry over
/// untouched). Nothing outside this file spells the raw keys.
@MainActor
final class EngineSettings: ObservableObject {
    static let shared = EngineSettings()

    /// User-visible lifecycle of the selected transcription engine. This is
    /// driven by actual runtime events, so the Status view never needs to poll.
    enum PreparationState: Equatable {
        case idle
        case loading(modelName: String)
        case ready(modelName: String)
        case failed(modelName: String)

        var loadingModelName: String? {
            guard case let .loading(modelName) = self else { return nil }
            return modelName
        }

        var failedModelName: String? {
            guard case let .failed(modelName) = self else { return nil }
            return modelName
        }
    }

    private let defaults: UserDefaults
    /// Invalidates a slow language resolution/model load when the user makes a
    /// newer selection before it finishes.
    private var preparationRevision = 0

    /// Which engine transcribes. Changing it drops the loaded model — a Whisper
    /// model and Apple's analyzer must never be resident at the same time.
    @Published var engine: TranscriptionEngine {
        didSet {
            guard oldValue != engine else { return }
            defaults.set(engine.rawValue, forKey: TranscriptionSettingsKeys.engine)
            engineConfigurationChanged()
        }
    }

    /// Which Whisper model transcribes, when the engine is WhisperKit.
    @Published var whisperVariant: WhisperVariant {
        didSet {
            guard oldValue != whisperVariant else { return }
            defaults.set(whisperVariant.id, forKey: TranscriptionSettingsKeys.whisperModel)
            // Changing the stored Whisper preference while Apple Speech is
            // active must not unload and reload Apple's analyzer.
            guard engine == .whisperKit else { return }
            engineConfigurationChanged()
        }
    }

    /// Which languages the current engine + model accept. Drives the language
    /// picker, the menu-bar language submenu, and the Settings row — so all three
    /// offer exactly what the engine can actually do.
    @Published private(set) var languageAvailability = LanguageAvailability(codes: ["en"])

    /// Published separately from download readiness: a model can be present on
    /// disk while Core ML is still specializing/loading it into memory.
    @Published private(set) var preparationState: PreparationState = .idle

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let storedEngine = TranscriptionEngineRouter.storedEngine(defaults: defaults)
        let storedVariant = TranscriptionEngineRouter.storedVariant(defaults: defaults)
        let resolvedVariant: WhisperVariant
        if storedEngine == .whisperKit,
           !WhisperModelManager.isDownloaded(variant: storedVariant.whisperKitVariant),
           let fallback = WhisperModelManager.downloadedFallback(excluding: storedVariant) {
            resolvedVariant = fallback
            defaults.set(fallback.id, forKey: TranscriptionSettingsKeys.whisperModel)
            Log.models.notice(
                "Recovered unavailable stored Whisper selection \(storedVariant.id, privacy: .public) with installed fallback \(fallback.id, privacy: .public)"
            )
        } else {
            resolvedVariant = storedVariant
        }
        self.engine = storedEngine
        self.whisperVariant = resolvedVariant
    }

    // MARK: - Readiness

    /// Whether dictation can run right now. `false` sends the user to the
    /// Transcription settings (or into onboarding) instead of letting them speak
    /// into a void.
    var isReadyToTranscribe: Bool {
        switch engine {
        case .whisperKit:
            return WhisperModelManager.isDownloaded(variant: whisperVariant.whisperKitVariant)
        case .appleSpeech:
            return engine.isSupportedOnThisMac
        }
    }

    /// Whether the user has ever completed engine setup — used to decide whether
    /// to run onboarding.
    var hasConfiguredEngine: Bool {
        defaults.string(forKey: TranscriptionSettingsKeys.engine) != nil && isReadyToTranscribe
    }

    /// Loads the configured engine before the user records and retains it in the
    /// shared runtime. Failures are logged here; onboarding uses the throwing
    /// runtime API directly so it can show verification errors in the UI.
    func prepareActiveEngine() async {
        preparationRevision += 1
        let revision = preparationRevision
        await prepareActiveEngine(revision: revision)
    }

    /// Stops and invalidates eager preparation before an active model is
    /// removed from disk.
    func unloadActiveEngine() async {
        preparationRevision += 1
        preparationState = .idle
        await TranscriptionRuntime.shared.unloadNow()
    }

    /// Removes a Whisper model without leaving a deleted variant presented as
    /// selected. If the removed model was selected, promote the first installed,
    /// hardware-eligible model. With no replacement, retain the download target
    /// but publish a failed/non-ready state rather than a false active selection.
    func deleteWhisperModel(_ variant: WhisperVariant) async {
        let wasSelected = variant == whisperVariant
        let wasResident = engine == .whisperKit && wasSelected

        if wasResident {
            await unloadActiveEngine()
        }

        WhisperModelManager.delete(variant: variant.whisperKitVariant)
        guard wasSelected, whisperVariant == variant else {
            Log.models.info(
                "Deleted inactive Whisper model: \(variant.id, privacy: .public)"
            )
            return
        }

        if let fallback = WhisperModelManager.downloadedFallback(excluding: variant) {
            Log.models.info(
                "Deleted selected Whisper model \(variant.id, privacy: .public); selecting installed fallback \(fallback.id, privacy: .public)"
            )
            whisperVariant = fallback
        } else {
            Log.models.notice(
                "Deleted selected Whisper model \(variant.id, privacy: .public); no installed fallback remains"
            )
            // Keep the removed variant as the user's download target, but make
            // the engine lifecycle explicitly unavailable. The model row no
            // longer renders a selected checkmark unless it is actually on disk.
            await prepareActiveEngine()
        }
    }

    /// Idempotent safety check started at key-down. Recording begins immediately
    /// while this prepares in parallel; the Status view shows the same loading
    /// state if the startup load has not finished or the runtime was reset.
    func prepareForRecording(_ resolution: TranscriptionEngineRouter.Resolution) async {
        let revision = preparationRevision
        await prepare(
            resolution,
            revision: revision,
            reason: "recording safety check"
        )
    }

    private func prepareActiveEngine(revision: Int) async {
        guard isReadyToTranscribe else {
            let modelName = engine == .whisperKit
                ? whisperVariant.displayName
                : String(localized: "onboarding_engine_apple_name")
            preparationState = .failed(modelName: modelName)
            Log.recording.error(
                "Engine preparation unavailable: \(modelName, privacy: .public) failed its readiness check"
            )
            await TranscriptionRuntime.shared.unloadNow()
            return
        }
        let resolution = await TranscriptionEngineRouter.resolve(
            selectedLanguage: SettingsManager.shared.currentLanguage,
            defaults: defaults
        )
        guard revision == preparationRevision, !Task.isCancelled else { return }
        await prepare(resolution, revision: revision, reason: "active configuration")
    }

    private func prepare(
        _ resolution: TranscriptionEngineRouter.Resolution,
        revision: Int,
        reason: String
    ) async {
        let modelName = resolution.whisperVariant?.displayName
            ?? String(localized: "onboarding_engine_apple_name")
        let residency = await TranscriptionRuntime.shared.residency(for: resolution)
        guard revision == preparationRevision, !Task.isCancelled else { return }

        if residency == .ready {
            preparationState = .ready(modelName: modelName)
            Log.recording.debug(
                "Engine preparation already ready: \(modelName, privacy: .public) (\(reason, privacy: .public))"
            )
            return
        }

        preparationState = .loading(modelName: modelName)
        Log.recording.info(
            "Engine preparation started: \(modelName, privacy: .public), runtime=\(residency.rawValue, privacy: .public), reason=\(reason, privacy: .public)"
        )
        let started = Date()
        do {
            try await TranscriptionRuntime.shared.prepare(resolution)
            guard revision == preparationRevision, !Task.isCancelled else { return }
            preparationState = .ready(modelName: modelName)
            let elapsed = Date().timeIntervalSince(started)
            Log.recording.info(
                "Engine preparation ready: \(modelName, privacy: .public) after \(String(format: "%.2f", elapsed), privacy: .public)s"
            )
        } catch is CancellationError {
            // Expected when the user changes engine/model while a load is active.
            guard revision == preparationRevision else { return }
            preparationState = .idle
            Log.recording.notice(
                "Engine preparation cancelled: \(modelName, privacy: .public)"
            )
        } catch {
            guard revision == preparationRevision else { return }
            preparationState = .failed(modelName: modelName)
            Log.recording.error(
                "Engine preparation failed: \(modelName, privacy: .public) - \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    // MARK: - Language availability

    /// Recomputes `languageAvailability` for the current engine + model.
    func refreshLanguageAvailability() async {
        let variant = engine == .whisperKit ? whisperVariant : nil
        languageAvailability = await TranscriptionLanguagePolicy.availability(
            engine: engine,
            variant: variant
        )
    }

    /// The languages the picker should offer, in the app's display order.
    /// A single-entry result means the picker is replaced by static text.
    func selectableLanguages() -> [SupportedLanguage] {
        SupportedLanguage.all.filter { languageAvailability.allows($0.code) }
    }

    /// Picker visibility follows engine capability, not the current async locale
    /// result. Apple Speech must remain selectable while its locale query loads;
    /// only English-only Whisper models are truly fixed to one language.
    var shouldShowLanguagePicker: Bool {
        TranscriptionLanguagePolicy.shouldShowPicker(
            engine: engine,
            variant: engine == .whisperKit ? whisperVariant : nil
        )
    }

    /// The language actually used for transcription, given the user's selection.
    func effectiveLanguage(selected: String) -> String {
        TranscriptionLanguagePolicy.effectiveLanguage(
            selected: selected,
            availability: languageAvailability
        )
    }

    /// Translation has no separate preference. English becomes the output
    /// language automatically when a multilingual Whisper model is active.
    func isTranslationActive(selectedLanguage: String) -> Bool {
        TranscriptionEngineRouter.shouldTranslateToEnglish(
            engine: engine,
            variant: engine == .whisperKit ? whisperVariant : nil,
            languageCode: effectiveLanguage(selected: selectedLanguage)
        )
    }

    /// Whether the user's selection is honored by the current engine. `false`
    /// means the UI must say which language is really being used.
    func isSelectionHonored(selected: String) -> Bool {
        TranscriptionLanguagePolicy.isSelectionHonored(
            selected: selected,
            availability: languageAvailability
        )
    }

    // MARK: - Change propagation

    /// Replaces the resident engine/model and re-resolves language availability
    /// after a configuration change.
    private func engineConfigurationChanged() {
        preparationRevision += 1
        let revision = preparationRevision
        preparationState = .idle
        Task {
            // Language capability is independent of model residency. Publish it
            // first so SwiftUI and the tray menu reflect the new selection while
            // the previous Core ML model is still unloading.
            await refreshLanguageAvailability()
            guard revision == preparationRevision, !Task.isCancelled else { return }
            await TranscriptionRuntime.shared.unloadNow()
            guard revision == preparationRevision, !Task.isCancelled else { return }
            await prepareActiveEngine(revision: revision)
        }
    }
}

/// A `CancellationError` does not prove the user pressed Cancel: URLSession and
/// WhisperKit can also produce one when connectivity disappears. Only cancellation
/// of the owning UI task is an intentional, silent cancellation.
enum ModelDownloadFailureDisposition: Equatable {
    case cancelledByUser
    case failed

    static func resolve(taskWasCancelled: Bool) -> Self {
        taskWasCancelled ? .cancelledByUser : .failed
    }
}
