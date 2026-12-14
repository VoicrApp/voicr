import Foundation
import VoicrCore

/// Owns the loaded transcription model across dictations.
///
/// Model load is the expensive part of local transcription, so the configured
/// engine is prepared as soon as setup completes or the app launches. The loaded
/// instance then stays resident for zero-latency dictation until the user changes
/// engine/model (or Apple's language), deletes the active model, or quits the app.
public actor TranscriptionRuntime {
    public static let shared = TranscriptionRuntime()

    public enum Residency: String, Sendable, Equatable {
        case notLoaded
        case loading
        case ready
    }

    typealias TranscriberFactory = @Sendable (
        TranscriptionEngineRouter.Resolution
    ) throws -> any FileTranscriber
    typealias ReadinessCheck = @Sendable (
        TranscriptionEngineRouter.Resolution
    ) -> EngineError?

    private var cacheKey: String?
    /// The configuration requested by the newest lifecycle operation. This can
    /// differ from `cacheKey` while a replacement waits for a decode/load.
    private var targetCacheKey: String?
    private var transcriber: (any FileTranscriber)?
    /// Serializes eager prepare/transcribe so two callers can't load the same
    /// model twice.
    private var activeLoad: Task<Void, Error>?
    /// Invalidates callers awaiting a load when the configuration is explicitly
    /// released. Without this guard, a cancelled old load could clear a newer
    /// engine after actor reentrancy.
    private var generation = 0
    /// A model switch waits for an in-flight decode to finish. This prevents a
    /// replacement model from loading while WhisperKit's decode task still
    /// retains the previous one.
    private var activeTranscription: (id: Int, task: Task<String, Error>)?
    private var nextTranscriptionID = 0
    private let makeTranscriber: TranscriberFactory
    private let readinessFailure: ReadinessCheck

    public init() {
        self.makeTranscriber = { try TranscriptionEngineRouter.makeTranscriber(for: $0) }
        self.readinessFailure = { TranscriptionEngineRouter.readinessFailure(for: $0) }
    }

    /// Test seam for exercising lifecycle transitions without loading real Core
    /// ML models or Apple Speech assets.
    init(
        makeTranscriber: @escaping TranscriberFactory,
        readinessFailure: @escaping ReadinessCheck
    ) {
        self.makeTranscriber = makeTranscriber
        self.readinessFailure = readinessFailure
    }

    // MARK: - Prepare

    /// Eagerly loads the selected engine and retains it for future dictations.
    /// Idempotent: concurrent callers for the same configuration await one load.
    public func prepare(_ resolution: TranscriptionEngineRouter.Resolution) async throws {
        let started = Date()
        VoicrLog.transcription.info(
            "Runtime.prepare requested key=\(resolution.cacheKey, privacy: .public) residency=\(self.residency(for: resolution).rawValue, privacy: .public)"
        )
        do {
            try await ensurePrepared(resolution)
            let elapsed = Date().timeIntervalSince(started)
            VoicrLog.transcription.info(
                "Runtime.prepare ready key=\(resolution.cacheKey, privacy: .public) after \(String(format: "%.2f", elapsed), privacy: .public)s"
            )
        } catch {
            let elapsed = Date().timeIntervalSince(started)
            VoicrLog.transcription.error(
                "Runtime.prepare failed key=\(resolution.cacheKey, privacy: .public) after \(String(format: "%.2f", elapsed), privacy: .public)s: \(String(describing: error), privacy: .public)"
            )
            throw error
        }
    }

    /// Cheap in-memory state check used by the UI. No filesystem access, model
    /// work, or polling is involved.
    public func residency(for resolution: TranscriptionEngineRouter.Resolution) -> Residency {
        guard targetCacheKey == resolution.cacheKey else { return .notLoaded }
        guard cacheKey == resolution.cacheKey, transcriber != nil, activeLoad == nil else {
            return .loading
        }
        return .ready
    }

    // MARK: - Transcribe

    public func transcribe(
        fileURL: URL,
        resolution: TranscriptionEngineRouter.Resolution
    ) async throws -> String {
        VoicrLog.transcription.info(
            "Runtime.transcribe requested key=\(resolution.cacheKey, privacy: .public) residency=\(self.residency(for: resolution).rawValue, privacy: .public)"
        )
        // Voicr records one dictation at a time, but serializing here keeps the
        // runtime correct if two callers ever overlap.
        await waitForActiveTranscription()
        try await ensurePrepared(resolution)
        VoicrLog.transcription.info(
            "Runtime.transcribe model ready key=\(resolution.cacheKey, privacy: .public); starting decode"
        )
        guard let transcriber else {
            throw EngineError.engineUnavailable(engine: resolution.engine.rawValue, reason: "no transcriber")
        }

        nextTranscriptionID += 1
        let transcriptionID = nextTranscriptionID
        let task = Task {
            try await transcriber.transcribe(
                fileURL: fileURL,
                language: resolution.languageCode,
                translateToEnglish: resolution.translateToEnglish
            )
        }
        activeTranscription = (transcriptionID, task)
        do {
            let result = try await task.value
            clearActiveTranscription(id: transcriptionID)
            VoicrLog.transcription.info(
                "Runtime.transcribe decode completed key=\(resolution.cacheKey, privacy: .public)"
            )
            return result
        } catch {
            clearActiveTranscription(id: transcriptionID)
            VoicrLog.transcription.error(
                "Runtime.transcribe decode failed key=\(resolution.cacheKey, privacy: .public): \(String(describing: error), privacy: .public)"
            )
            throw error
        }
    }

    // MARK: - Lifecycle

    /// Builds and prepares the transcriber for `resolution`, reusing the cached
    /// one when the configuration hasn't changed. Concurrent callers await the
    /// same load rather than starting a second one.
    private func ensurePrepared(_ resolution: TranscriptionEngineRouter.Resolution) async throws {
        if let failure = readinessFailure(resolution) {
            throw failure
        }

        if targetCacheKey == resolution.cacheKey,
           cacheKey == resolution.cacheKey,
           transcriber != nil {
            // Already the right engine+model. Await any load still in flight.
            let expectedGeneration = generation
            if let activeLoad {
                VoicrLog.transcription.info(
                    "Runtime.ensurePrepared awaiting existing load key=\(resolution.cacheKey, privacy: .public)"
                )
                try await activeLoad.value
                VoicrLog.transcription.info(
                    "Runtime.ensurePrepared existing load returned key=\(resolution.cacheKey, privacy: .public)"
                )
            } else {
                VoicrLog.transcription.debug(
                    "Runtime.ensurePrepared cache hit key=\(resolution.cacheKey, privacy: .public)"
                )
            }
            guard generation == expectedGeneration,
                  cacheKey == resolution.cacheKey,
                  transcriber != nil else {
                throw CancellationError()
            }
            return
        }

        // Claim this transition before suspending below. If two setting changes
        // are waiting on the same decode, only the later generation may proceed,
        // regardless of which task the executor happens to resume first.
        generation += 1
        let transitionGeneration = generation
        targetCacheKey = resolution.cacheKey
        VoicrLog.transcription.info(
            "Runtime.ensurePrepared transition generation=\(transitionGeneration) from=\(self.cacheKey ?? "none", privacy: .public) to=\(resolution.cacheKey, privacy: .public)"
        )

        // Never overlap two large model instances. If settings change while a
        // file is decoding, finish that dictation with its captured resolution
        // before replacing the resident engine.
        await waitForActiveTranscription()
        guard generation == transitionGeneration else { throw CancellationError() }

        // Another caller may have prepared this configuration while the actor
        // was suspended above.
        if targetCacheKey == resolution.cacheKey,
           cacheKey == resolution.cacheKey,
           transcriber != nil {
            let expectedGeneration = generation
            if let activeLoad { try await activeLoad.value }
            guard generation == expectedGeneration,
                  cacheKey == resolution.cacheKey,
                  transcriber != nil else {
                throw CancellationError()
            }
            return
        }

        // Different configuration — drop the old model before loading a new one
        // so two models are never resident at once.
        let previousLoad = activeLoad
        previousLoad?.cancel()
        activeLoad = nil
        if let previousLoad {
            VoicrLog.transcription.notice(
                "Runtime.ensurePrepared cancelling previous model load before \(resolution.cacheKey, privacy: .public)"
            )
            _ = try? await previousLoad.value
            VoicrLog.transcription.info("Runtime.ensurePrepared previous model load returned")
        }
        guard generation == transitionGeneration else { throw CancellationError() }

        await releaseCurrent(generation: transitionGeneration)
        guard generation == transitionGeneration else { throw CancellationError() }

        let built = try makeTranscriber(resolution)
        transcriber = built
        cacheKey = resolution.cacheKey
        VoicrLog.transcription.info(
            "Runtime.ensurePrepared created transcriber key=\(resolution.cacheKey, privacy: .public); loading now"
        )

        let load = Task { try await built.prepare() }
        activeLoad = load
        do {
            try await load.value
            guard generation == transitionGeneration, cacheKey == resolution.cacheKey else {
                throw CancellationError()
            }
            activeLoad = nil
        } catch {
            if generation == transitionGeneration {
                activeLoad = nil
                transcriber = nil
                cacheKey = nil
                targetCacheKey = nil
            }
            throw error
        }
    }

    /// Releases the loaded model immediately. Called only when the user changes
    /// engine/model or deletes the active model. Apple language changes replace
    /// the locale-bound transcriber through `prepare(_:)`.
    public func unloadNow() async {
        generation += 1
        let unloadGeneration = generation
        targetCacheKey = nil
        VoicrLog.transcription.info(
            "Runtime.unload requested generation=\(unloadGeneration) current=\(self.cacheKey ?? "none", privacy: .public)"
        )
        await waitForActiveTranscription()
        guard generation == unloadGeneration else { return }

        let previousLoad = activeLoad
        previousLoad?.cancel()
        activeLoad = nil
        if let previousLoad { _ = try? await previousLoad.value }
        guard generation == unloadGeneration else { return }
        await releaseCurrent(generation: unloadGeneration)
        VoicrLog.transcription.info("Runtime.unload completed generation=\(unloadGeneration)")
    }

    private func releaseCurrent(generation expectedGeneration: Int) async {
        let releasedCacheKey = cacheKey
        if let releasedCacheKey {
            VoicrLog.transcription.info(
                "Runtime.releaseCurrent unloading key=\(releasedCacheKey, privacy: .public)"
            )
        }
        await transcriber?.unload()
        guard generation == expectedGeneration, cacheKey == releasedCacheKey else { return }
        transcriber = nil
        cacheKey = nil
        if let releasedCacheKey {
            VoicrLog.transcription.info(
                "Runtime.releaseCurrent released key=\(releasedCacheKey, privacy: .public)"
            )
        }
    }

    private func waitForActiveTranscription() async {
        guard let active = activeTranscription else { return }
        VoicrLog.transcription.notice(
            "Runtime lifecycle waiting for active transcription id=\(active.id)"
        )
        _ = try? await active.task.value
        clearActiveTranscription(id: active.id)
        VoicrLog.transcription.info(
            "Runtime lifecycle active transcription finished id=\(active.id)"
        )
    }

    private func clearActiveTranscription(id: Int) {
        guard activeTranscription?.id == id else { return }
        activeTranscription = nil
    }
}
