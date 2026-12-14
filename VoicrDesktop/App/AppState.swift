import SwiftUI
import SwiftData
import Combine
import VoicrCore
import VoicrTranscription

/// Global application state shared across all views
@MainActor
class AppState: ObservableObject {
    // MARK: - Recording State

    enum RecordingStatus: Equatable {
        case idle
        case recording
        case processing
        case error(String)
    }

    enum RecordingMode {
        case dictation
        case note
    }

    @Published var recordingStatus: RecordingStatus = .idle
    private var currentRecordingMode: RecordingMode = .dictation
    @Published var lastError: String?
    @Published var lastResult: DictationResult?
    @Published var storeHealthy: Bool = true

    // MARK: - Onboarding gate

    /// The single flag deciding what the app's one window shows: onboarding when
    /// `false`, the app when `true`.
    ///
    /// Two conditions produce `true`, not one — the user finished setup *and* there
    /// is a usable transcription engine. The second catches a 2.x upgrade (those
    /// installs never had onboarding, so they have no local model) and the case where
    /// someone deleted their model, both of which leave an app that can't dictate.
    @Published var isOnboarded: Bool = false

    static func resolveIsOnboarded(in context: ModelContext) -> Bool {
        let settings = AppSettings.resolve(in: context)
        guard settings.onboardingCompleted else { return false }
        return EngineSettings.shared.isReadyToTranscribe
    }

    // MARK: - Main Window Navigation

    /// Currently-selected sidebar tab in the main window. Published so other
    /// services (e.g. the floating Learning Results panel) can switch tabs
    /// remotely.
    @Published var mainWindowTab: MainWindowTab = .status

    // Prevent concurrent state transitions
    private var isTransitioning = false
    /// True while `startRecording()`'s Task is in flight (engine resolve, mic
    /// permission prompt, recorder start). FN can be released in that window:
    /// `stopRecording()` would return early (status still `.idle`, or
    /// `isTransitioning`), losing the key-up and leaving the recorder running
    /// with nobody holding FN. The stop is remembered and replayed once the
    /// start finishes.
    private var isStarting = false
    private var stopRequestedDuringStart = false

    // Timer to auto-clear error state
    private var errorRecoveryTask: Task<Void, Never>?

    // Model container for saving history
    var modelContainer: ModelContainer?

    // Reference to AppDelegate
    weak var appDelegate: AppDelegate?

    // MARK: - Services

    let recordingService = RecordingService()
    let contextDetector = ContextDetector()
    let soundService = SoundService.shared

    /// The top-right dictation panel. Swappable so tests can observe states.
    var panel: DictationPanelPresenting = ToastManager.shared

    /// Captured when recording starts, so a settings change mid-dictation can't
    /// switch engines under an in-flight transcription.
    private var activeResolution: TranscriptionEngineRouter.Resolution?
    /// Owns the system-output mute for exactly one recording lifecycle. A token
    /// prevents a stale stop/cancel task from restoring a newer recording.
    private var volumeMuteSessionID: UUID?
    /// Owns the stopped M4A for the entire transcription pipeline. Its lease is
    /// discarded on success, silence, empty output, error, cancellation, or quit.
    private var processingRecordingFile: TemporaryRecordingLease?

    // MARK: - Status Icon

    private func updateStatusIcon() {
        let iconState: StatusItemController.VisualState
        switch recordingStatus {
        case .idle:
            iconState = .idle
        case .recording:
            iconState = currentRecordingMode == .note ? .recordingNote : .recording
        case .processing:
            iconState = .processing
        case .error:
            iconState = .error
        }
        appDelegate?.updateStatusIcon(iconState)
    }

    // MARK: - Recording Actions

    func startRecording(mode: RecordingMode = .dictation) {
        // The error status outlives its panel message (5 s vs 3 s); don't let a
        // stale error swallow FN presses in between.
        if case .error = recordingStatus { clearError() }

        guard case .idle = recordingStatus else {
            Log.recording.debug("startRecording: not idle, current status: \(String(describing: self.recordingStatus))")
            return
        }

        guard !isTransitioning else {
            Log.recording.debug("startRecording: already transitioning, ignoring")
            return
        }

        isTransitioning = true
        isStarting = true
        stopRequestedDuringStart = false
        currentRecordingMode = mode

        Task {
            defer {
                // isTransitioning must be cleared before the replayed stop runs.
                isTransitioning = false
                isStarting = false
                if stopRequestedDuringStart {
                    stopRequestedDuringStart = false
                    if case .recording = recordingStatus {
                        Log.recording.debug("startRecording: replaying stop requested during start")
                        stopRecording()
                    }
                }
            }
            do {
                Log.recording.info("startRecording: starting in \(mode == .note ? "note" : "dictation") mode...")

                // Resolve the engine before recording so a missing model is
                // reported now, not after the user has already spoken.
                let resolution = await TranscriptionEngineRouter.resolve(
                    selectedLanguage: SettingsManager.shared.currentLanguage
                )
                if let failure = TranscriptionEngineRouter.readinessFailure(for: resolution) {
                    Log.recording.warning("startRecording: engine not ready - \(String(describing: failure))")
                    setError(Self.message(for: failure))
                    soundService.playError()
                    return
                }
                activeResolution = resolution

                // Startup/configuration changes normally keep this instance
                // resident. This idempotent key-down check is the recovery path
                // for memory pressure, a failed startup load, or any unexpected
                // runtime reset. It must not delay audio capture: the load runs
                // while the user speaks, and transcribe() later awaits this same
                // task only if it has not finished yet.
                Task(priority: .userInitiated) {
                    await EngineSettings.shared.prepareForRecording(resolution)
                }

                recordingStatus = .recording
                updateStatusIcon()
                _ = try await recordingService.startRecording()
                soundService.playStartRecording()
                panel.levelProvider = { [recordingService] in
                    await recordingService.getCurrentAmplitude()
                }
                panel.update(.listening(isNote: mode == .note))
                volumeMuteSessionID = SystemVolumeController.shared.beginMutedSession(
                    ifEnabled: SettingsManager.shared.muteAudioWhileRecording
                )

                Log.recording.info("startRecording: recording started successfully")
            } catch {
                Log.recording.error("startRecording: error - \(error)")
                setError(Self.message(for: error))
                soundService.playError()
            }
        }
    }

    func stopRecording() {
        if isStarting {
            stopRequestedDuringStart = true
            Log.recording.debug("stopRecording: start in flight, deferring stop")
            return
        }

        guard case .recording = recordingStatus else {
            Log.recording.debug("stopRecording: not recording, current status: \(String(describing: self.recordingStatus))")
            return
        }

        guard !isTransitioning else {
            Log.recording.debug("stopRecording: already transitioning, ignoring")
            return
        }

        isTransitioning = true

        Task {
            defer { isTransitioning = false }
            do {
                Log.recording.info("stopRecording: stopping...")
                recordingStatus = .processing
                updateStatusIcon()
                panel.update(.transcribing)

                // Stop the recorder before restoring output. Keeping the mute
                // through this await guarantees that "Processing" means audio
                // capture has genuinely ended, including for long recordings.
                let audioURL: URL
                do {
                    audioURL = try await recordingService.stopRecording()
                } catch {
                    endVolumeMuteSession()
                    throw error
                }
                endVolumeMuteSession()
                soundService.playStopRecording()
                Log.recording.info("stopRecording: got audio file at \(audioURL.path)")

                let recordingFile = TemporaryRecordingLease(url: audioURL)
                processingRecordingFile = recordingFile
                defer {
                    recordingFile.discard()
                    if processingRecordingFile === recordingFile {
                        processingRecordingFile = nil
                    }
                }

                // Check if recording was silent — skip transcription, since Whisper
                // hallucinates text onto silence
                if await recordingService.wasLastRecordingSilent() {
                    Log.recording.info("stopRecording: silent recording detected, skipping transcription")
                    panel.update(.message(String(localized: "panel_didnt_catch_that"), isError: false))
                    recordingStatus = .idle
                    updateStatusIcon()
                    return
                }

                // Get prompt and skip polishing based on mode
                let prompt: String
                let skipPolishing: Bool
                let context: AppContext?

                if currentRecordingMode == .note {
                    // Note mode: skip rules, use default prompt settings directly
                    prompt = SettingsManager.shared.defaultPrompt
                    skipPolishing = SettingsManager.shared.skipPolishingForDefault
                    context = nil
                    Log.recording.debug("stopRecording: NOTE mode - prompt=\(prompt), skipPolishing=\(skipPolishing)")
                } else {
                    // Dictation mode: detect context, match rules
                    let detectedContext = contextDetector.detectContext()
                    context = detectedContext
                    prompt = SettingsManager.shared.getPromptForContext(detectedContext)
                    skipPolishing = SettingsManager.shared.shouldSkipPolishing(for: detectedContext)
                    Log.recording.debug("stopRecording: DICTATION mode - app: \(detectedContext.appName ?? "nil"), prompt=\(prompt), skipPolishing=\(skipPolishing)")
                }

                // Transcribe locally. The resolution was captured at record start
                // so a mid-dictation settings change can't switch engines here.
                let resolution: TranscriptionEngineRouter.Resolution
                if let captured = activeResolution {
                    resolution = captured
                } else {
                    resolution = await TranscriptionEngineRouter.resolve(
                        selectedLanguage: SettingsManager.shared.currentLanguage
                    )
                }
                activeResolution = nil

                Log.recording.info("stopRecording: transcribing with \(resolution.engine.rawValue)...")
                let transcribeStart = CFAbsoluteTimeGetCurrent()
                let transcript: String
                do {
                    // A recording keeps the resolution captured at key-down. If
                    // settings changed meanwhile, restore the newly selected
                    // engine/model after this in-flight dictation completes.
                    defer { Task { await EngineSettings.shared.prepareActiveEngine() } }
                    transcript = try await TranscriptionRuntime.shared.transcribe(
                        fileURL: audioURL,
                        resolution: resolution
                    )
                }
                let transcribeDuration = CFAbsoluteTimeGetCurrent() - transcribeStart
                Log.recording.info("stopRecording: transcribed in \(String(format: "%.2f", transcribeDuration))s")

                // Nothing was said (or nothing survived the hallucination filter).
                // Bail quietly rather than pasting an empty string.
                guard !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    Log.recording.info("stopRecording: empty transcript, nothing to paste")
                    panel.update(.message(String(localized: "panel_didnt_catch_that"), isError: false))
                    recordingStatus = .idle
                    updateStatusIcon()
                    return
                }

                // Decided once so the panel and polish() can never disagree.
                let shouldPolish = Self.willPolish(
                    prompt: prompt,
                    skipPolishing: skipPolishing,
                    isEngineConfigured: AIEngine.shared.isConfigured
                )
                if shouldPolish {
                    panel.update(.polishing(raw: transcript))
                } else {
                    Log.recording.debug("stopRecording: polishing skipped (skipPolishing=\(skipPolishing), emptyPrompt=\(prompt.isEmpty))")
                }
                let result = await polish(
                    transcript: transcript,
                    prompt: prompt,
                    shouldPolish: shouldPolish
                )
                lastResult = result

                // Handle result based on mode
                if currentRecordingMode == .note {
                    await handleNoteResult(result)
                } else {
                    await handleResult(result, context: context!)
                }

                recordingStatus = .idle
                updateStatusIcon()

                // Play completion sound
                soundService.playComplete()

            } catch {
                Log.recording.error("stopRecording: error - \(error)")
                setError(Self.message(for: error))
                soundService.playError()
            }
        }
    }

    func cancelRecording() {
        Task {
            await recordingService.cancelRecording()
            panel.dismiss()
            processingRecordingFile?.discard()
            processingRecordingFile = nil
            endVolumeMuteSession()
            activeResolution = nil
            recordingStatus = .idle
            updateStatusIcon()
        }
    }

    private func endVolumeMuteSession() {
        guard let sessionID = volumeMuteSessionID else { return }
        SystemVolumeController.shared.endMutedSession(sessionID)
        volumeMuteSessionID = nil
    }

    /// AppKit gives us a short asynchronous termination window for finalizing an
    /// active recorder. Stopped files are synchronously discarded before reply.
    var requiresRecordingCleanupBeforeTermination: Bool {
        if processingRecordingFile != nil || volumeMuteSessionID != nil || isTransitioning {
            return true
        }
        switch recordingStatus {
        case .recording, .processing:
            return true
        case .idle, .error:
            return false
        }
    }

    func prepareForTermination() async {
        await recordingService.cancelRecording()
        // Let a concurrently finishing stopRecording continuation publish its
        // lease before the final synchronous discard.
        await Task.yield()
        processingRecordingFile?.discard()
        processingRecordingFile = nil
        endVolumeMuteSession()
        activeResolution = nil
    }

    // MARK: - Polishing

    /// Rewrites the transcript through the configured AI engine, if there is one.
    ///
    /// **The transcript is never lost.** No engine configured, a provider error, a
    /// timeout, an empty response, a guardrail refusal — every failure path
    /// returns the raw transcript. That is strictly better than 2.x, where an API
    /// failure meant the dictation vanished entirely.
    private func polish(
        transcript: String,
        prompt: String,
        shouldPolish: Bool
    ) async -> DictationResult {
        guard shouldPolish else {
            Log.recording.debug("polish: skipped (emptyPrompt=\(prompt.isEmpty))")
            return .raw(transcript)
        }

        let started = CFAbsoluteTimeGetCurrent()
        do {
            let polished = try await AIEngine.shared.rewrite(text: transcript, instruction: prompt)
            let trimmed = polished.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                Log.recording.warning("polish: engine returned empty text, keeping the transcript")
                return .raw(transcript)
            }
            let duration = CFAbsoluteTimeGetCurrent() - started
            Log.recording.info("polish: rewrote in \(String(format: "%.2f", duration))s")
            return DictationResult(content: trimmed, transcription: transcript, wasPolished: true)
        } catch {
            // Surface it, but don't fail the dictation: the words still land.
            Log.recording.error("polish: failed - \(error.localizedDescription)")
            return .raw(transcript)
        }
    }

    /// Whether a transcript goes through the AI rewrite. Shared by the panel
    /// (to show "Polishing…") and `polish()` so the two can never disagree.
    static func willPolish(prompt: String, skipPolishing: Bool, isEngineConfigured: Bool) -> Bool {
        !skipPolishing && !prompt.isEmpty && isEngineConfigured
    }

    // MARK: - Engine errors

    /// Maps a typed engine failure to a user-facing message. The engine packages
    /// deliberately carry no English, so the mapping lives here with the string
    /// catalog.
    private static func message(for error: EngineError) -> String {
        switch error {
        case .modelNotDownloaded:
            return String(localized: "error_model_not_downloaded")
        case .needsNewerOS:
            return String(localized: "error_engine_needs_newer_os")
        case .localeUnsupported:
            return String(localized: "error_language_unsupported")
        case .engineUnavailable:
            return String(localized: "error_engine_unavailable")
        case .emptyResult:
            return String(localized: "error_no_speech")
        case .transcriptionFailed:
            return String(localized: "error_transcription_failed")
        }
    }

    /// Converts failures crossing async/framework boundaries into safe UI copy.
    /// Internal visibility keeps the complete mapping regression-testable.
    static func message(for error: Error) -> String {
        if let engineError = error as? EngineError {
            return message(for: engineError)
        }
        // Swift errors normally retain their concrete type, but an Objective-C
        // framework boundary can leave only the bridged NSError. Never expose a
        // module name and numeric code (for example, "EngineError error 4") to
        // the user if that happens.
        if (error as NSError).domain == "VoicrCore.EngineError" {
            return String(localized: "error_transcription_failed")
        }
        if let recordingError = error as? RecordingService.RecordingError {
            switch recordingError {
            case .microphonePermissionDenied:
                return String(localized: "error_mic_permission_denied")
            case .microphoneUnavailable:
                return String(localized: "error_mic_unavailable")
            case .recordingInProgress,
                 .noRecordingInProgress,
                 .recordingFailed,
                 .fileNotFound:
                return String(localized: "error_transcription_failed")
            }
        }
        return error.localizedDescription
    }

    // MARK: - Result Handling

    private func handleResult(_ result: DictationResult, context: AppContext) async {
        Log.recording.debug("handleResult: processing result")

        // Auto-paste into active input
        await ClipboardService.shared.insert(result.content)
        Log.recording.debug("handleResult: inserted into active input")

        // Show completion tooltip
        panel.update(.final(.copied(text: result.content)))

        // Save to history
        let recording = await saveToHistory(result, context: context)
        Log.recording.debug("handleResult: completed")
    }

    private func handleNoteResult(_ result: DictationResult) async {
        Log.recording.debug("handleNoteResult: processing result")

        // Save as Note (no paste)
        guard let container = modelContainer else {
            Log.recording.warning("handleNoteResult: no modelContainer available")
            panel.update(.message(String(localized: "panel_note_not_saved"), isError: true))
            return
        }

        var noteId: UUID?

        do {
            let context = container.mainContext

            // Save as Note with dedup check.
            let hash = Note.generateContentHash(result.content)
            let hashPredicate = #Predicate<Note> { $0.contentHash == hash }
            let existing = try context.fetch(FetchDescriptor<Note>(predicate: hashPredicate))
            if let existingNote = existing.first {
                noteId = existingNote.id
                Log.recording.debug("handleNoteResult: deduped to existing note \(existingNote.id)")
            } else {
                let note = Note(content: result.content)
                context.insert(note)
                noteId = note.id
                Log.recording.debug("handleNoteResult: saved note")
            }

            // Also save to recording history
            let recording = Recording(
                content: result.content,
                language: SettingsManager.shared.currentLanguage,
                contextApp: nil
            )
            context.insert(recording)

            try context.save()
            Log.recording.debug("handleNoteResult: completed")

            // Show completion tooltip
            panel.update(.final(.noteSaved(text: result.content)))
        } catch {
            Log.recording.error("handleNoteResult: failed to save - \(error)")
            panel.update(.message(String(localized: "panel_note_not_saved"), isError: true))
        }
    }

    @discardableResult
    private func saveToHistory(_ result: DictationResult, context: AppContext) async -> Recording? {
        guard let container = modelContainer else {
            Log.recording.warning("saveToHistory: no modelContainer available")
            return nil
        }

        let recording = Recording(
            content: result.content,
            language: SettingsManager.shared.currentLanguage,
            contextApp: context.bundleIdentifier
        )

        do {
            let context = container.mainContext
            context.insert(recording)
            try context.save()
            Log.recording.debug("saveToHistory: saved recording")
            return recording
        } catch {
            Log.recording.error("saveToHistory: failed to save - \(error)")
            return nil
        }
    }

    // MARK: - Error Handling

    func clearError() {
        errorRecoveryTask?.cancel()
        errorRecoveryTask = nil
        lastError = nil
        if case .error = recordingStatus {
            recordingStatus = .idle
            updateStatusIcon()
        }
    }

    /// Sets the error state, shows it in the dictation panel, and automatically
    /// returns to idle after 5 seconds.
    func setError(_ message: String) {
        errorRecoveryTask?.cancel()
        panel.update(.message(message, isError: true))
        recordingStatus = .error(message)
        updateStatusIcon()
        lastError = message
        errorRecoveryTask = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            if case .error = recordingStatus {
                recordingStatus = .idle
                updateStatusIcon()
            }
        }
    }
}

// MARK: - Models

struct AppContext {
    let bundleIdentifier: String?
    let appName: String?
}
