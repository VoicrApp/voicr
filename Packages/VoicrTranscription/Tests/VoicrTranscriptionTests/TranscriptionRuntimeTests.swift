import Foundation
import Testing
@testable import VoicrTranscription

@Suite("TranscriptionRuntime lifecycle")
struct TranscriptionRuntimeTests {
    @Test("Preparing the same Whisper model twice reuses one loaded instance")
    func sameModelIsReused() async throws {
        let log = LifecycleEventLog()
        let small = LifecycleTranscriber(name: "small", log: log)
        let runtime = makeRuntime([whisper(.small).cacheKey: small])

        try await runtime.prepare(whisper(.small))
        try await runtime.prepare(whisper(.small))

        let events = await log.snapshot()
        #expect(events == ["small.prepare.start", "small.prepare.end"])
    }

    @Test("Residency reports not loaded, loading, ready, then not loaded")
    func residencyTracksTheActualRuntimeLifecycle() async throws {
        let log = LifecycleEventLog()
        let resolution = whisper(.small)
        let small = LifecycleTranscriber(
            name: "small",
            prepareDelay: .milliseconds(50),
            log: log
        )
        let runtime = makeRuntime([resolution.cacheKey: small])

        let initial = await runtime.residency(for: resolution)
        #expect(initial == .notLoaded)

        let load = Task { try await runtime.prepare(resolution) }
        await log.wait(for: "small.prepare.start")
        let duringLoad = await runtime.residency(for: resolution)
        #expect(duringLoad == .loading)

        try await load.value
        let afterLoad = await runtime.residency(for: resolution)
        #expect(afterLoad == .ready)

        await runtime.unloadNow()
        let afterUnload = await runtime.residency(for: resolution)
        #expect(afterUnload == .notLoaded)
    }

    @Test("A model that fails to prepare is never reported ready")
    func failedPreparationClearsResidency() async {
        let log = LifecycleEventLog()
        let resolution = whisper(.small)
        let damaged = LifecycleTranscriber(
            name: "damaged",
            failsPreparation: true,
            log: log
        )
        let runtime = makeRuntime([resolution.cacheKey: damaged])

        do {
            try await runtime.prepare(resolution)
            Issue.record("A damaged model unexpectedly prepared")
        } catch LifecycleTestError.prepareFailed {
            // Expected.
        } catch {
            Issue.record("Unexpected preparation error: \(error)")
        }

        let residency = await runtime.residency(for: resolution)
        #expect(residency == .notLoaded)
    }

    @Test("Changing Whisper models unloads the old model before loading the new one")
    func whisperModelChangeReplacesResidentModel() async throws {
        let log = LifecycleEventLog()
        let small = LifecycleTranscriber(name: "small", log: log)
        let medium = LifecycleTranscriber(name: "medium", log: log)
        let runtime = makeRuntime([
            whisper(.small).cacheKey: small,
            whisper(.mediumEn).cacheKey: medium,
        ])

        try await runtime.prepare(whisper(.small))
        try await runtime.prepare(whisper(.mediumEn))

        let events = await log.snapshot()
        #expect(events == [
            "small.prepare.start",
            "small.prepare.end",
            "small.unload",
            "medium.prepare.start",
            "medium.prepare.end",
        ])
    }

    @Test("Switching engines unloads each previous engine before replacement")
    func engineChangesUnloadPreviousEngine() async throws {
        let log = LifecycleEventLog()
        let small = LifecycleTranscriber(name: "small", log: log)
        let apple = LifecycleTranscriber(name: "apple", log: log)
        let runtime = makeRuntime([
            whisper(.small).cacheKey: small,
            appleEnglish.cacheKey: apple,
        ])

        try await runtime.prepare(whisper(.small))
        try await runtime.prepare(appleEnglish)
        try await runtime.prepare(whisper(.small))

        let events = await log.snapshot()
        #expect(events == [
            "small.prepare.start",
            "small.prepare.end",
            "small.unload",
            "apple.prepare.start",
            "apple.prepare.end",
            "apple.unload",
            "small.prepare.start",
            "small.prepare.end",
        ])
    }

    @Test("A model change cancels an unfinished old load and unloads it")
    func modelChangeCancelsOldLoad() async throws {
        let log = LifecycleEventLog()
        let small = LifecycleTranscriber(name: "small", prepareDelay: .seconds(10), log: log)
        let medium = LifecycleTranscriber(name: "medium", log: log)
        let runtime = makeRuntime([
            whisper(.small).cacheKey: small,
            whisper(.mediumEn).cacheKey: medium,
        ])

        let oldLoad = Task { try await runtime.prepare(whisper(.small)) }
        await log.wait(for: "small.prepare.start")
        try await runtime.prepare(whisper(.mediumEn))
        _ = try? await oldLoad.value

        let events = await log.snapshot()
        #expect(events == [
            "small.prepare.start",
            "small.unload",
            "medium.prepare.start",
            "medium.prepare.end",
        ])
    }

    @Test("A model switch waits for an in-flight transcription before unloading")
    func modelChangeWaitsForTranscription() async throws {
        let log = LifecycleEventLog()
        let small = LifecycleTranscriber(name: "small", transcribeDelay: .milliseconds(50), log: log)
        let medium = LifecycleTranscriber(name: "medium", log: log)
        let runtime = makeRuntime([
            whisper(.small).cacheKey: small,
            whisper(.mediumEn).cacheKey: medium,
        ])

        try await runtime.prepare(whisper(.small))
        let transcription = Task {
            try await runtime.transcribe(
                fileURL: URL(fileURLWithPath: "/tmp/voicr-runtime-test.m4a"),
                resolution: whisper(.small)
            )
        }
        await log.wait(for: "small.transcribe.start")
        let replacement = Task { try await runtime.prepare(whisper(.mediumEn)) }

        _ = try await transcription.value
        try await replacement.value

        let events = await log.snapshot()
        let transcriptionEnd = try #require(events.firstIndex(of: "small.transcribe.end"))
        let unload = try #require(events.firstIndex(of: "small.unload"))
        let replacementLoad = try #require(events.firstIndex(of: "medium.prepare.start"))
        #expect(transcriptionEnd < unload)
        #expect(unload < replacementLoad)
    }

    @Test("The latest of several changes waiting on a transcription wins")
    func latestWaitingTransitionWins() async throws {
        let log = LifecycleEventLog()
        let small = LifecycleTranscriber(name: "small", transcribeDelay: .milliseconds(80), log: log)
        let medium = LifecycleTranscriber(name: "medium", log: log)
        let apple = LifecycleTranscriber(name: "apple", log: log)
        let runtime = makeRuntime([
            whisper(.small).cacheKey: small,
            whisper(.mediumEn).cacheKey: medium,
            appleEnglish.cacheKey: apple,
        ])

        try await runtime.prepare(whisper(.small))
        let transcription = Task {
            try await runtime.transcribe(
                fileURL: URL(fileURLWithPath: "/tmp/voicr-runtime-latest-test.m4a"),
                resolution: whisper(.small)
            )
        }
        await log.wait(for: "small.transcribe.start")

        let olderChange = Task { try await runtime.prepare(whisper(.mediumEn)) }
        try await Task.sleep(for: .milliseconds(5))
        let latestChange = Task { try await runtime.prepare(appleEnglish) }

        _ = try await transcription.value
        _ = try? await olderChange.value
        try await latestChange.value

        let events = await log.snapshot()
        #expect(!events.contains("medium.prepare.start"))
        #expect(events.contains("apple.prepare.end"))
    }

    @Test("A newer request for the resident model cancels a pending replacement")
    func residentModelCanBecomeLatestTargetAgain() async throws {
        let log = LifecycleEventLog()
        let small = LifecycleTranscriber(name: "small", transcribeDelay: .milliseconds(80), log: log)
        let medium = LifecycleTranscriber(name: "medium", log: log)
        let runtime = makeRuntime([
            whisper(.small).cacheKey: small,
            whisper(.mediumEn).cacheKey: medium,
        ])

        try await runtime.prepare(whisper(.small))
        let transcription = Task {
            try await runtime.transcribe(
                fileURL: URL(fileURLWithPath: "/tmp/voicr-runtime-resident-test.m4a"),
                resolution: whisper(.small)
            )
        }
        await log.wait(for: "small.transcribe.start")

        let pendingReplacement = Task { try await runtime.prepare(whisper(.mediumEn)) }
        try await Task.sleep(for: .milliseconds(5))
        let latestRequest = Task { try await runtime.prepare(whisper(.small)) }

        _ = try await transcription.value
        _ = try? await pendingReplacement.value
        try await latestRequest.value

        let events = await log.snapshot()
        #expect(!events.contains("small.unload"))
        #expect(!events.contains("medium.prepare.start"))
    }

    private func makeRuntime(
        _ transcribers: [String: LifecycleTranscriber]
    ) -> TranscriptionRuntime {
        TranscriptionRuntime(
            makeTranscriber: { resolution in
                guard let transcriber = transcribers[resolution.cacheKey] else {
                    throw LifecycleTestError.missingTranscriber(resolution.cacheKey)
                }
                return transcriber
            },
            readinessFailure: { _ in nil }
        )
    }

    private func whisper(_ variant: WhisperVariant) -> TranscriptionEngineRouter.Resolution {
        TranscriptionEngineRouter.Resolution(
            engine: .whisperKit,
            whisperVariant: variant,
            languageCode: "en",
            isSelectedLanguageHonored: true,
            translateToEnglish: false
        )
    }

    private var appleEnglish: TranscriptionEngineRouter.Resolution {
        TranscriptionEngineRouter.Resolution(
            engine: .appleSpeech,
            whisperVariant: nil,
            languageCode: "en",
            isSelectedLanguageHonored: true,
            translateToEnglish: false
        )
    }
}

private enum LifecycleTestError: Error {
    case missingTranscriber(String)
    case prepareFailed
}

private actor LifecycleEventLog {
    private var events: [String] = []
    private var waiters: [String: [CheckedContinuation<Void, Never>]] = [:]

    func append(_ event: String) {
        events.append(event)
        let continuations = waiters.removeValue(forKey: event) ?? []
        continuations.forEach { $0.resume() }
    }

    func wait(for event: String) async {
        guard !events.contains(event) else { return }
        await withCheckedContinuation { continuation in
            waiters[event, default: []].append(continuation)
        }
    }

    func snapshot() -> [String] { events }
}

private actor LifecycleTranscriber: FileTranscriber {
    let name: String
    let prepareDelay: Duration
    let transcribeDelay: Duration
    let failsPreparation: Bool
    let log: LifecycleEventLog

    init(
        name: String,
        prepareDelay: Duration = .zero,
        transcribeDelay: Duration = .zero,
        failsPreparation: Bool = false,
        log: LifecycleEventLog
    ) {
        self.name = name
        self.prepareDelay = prepareDelay
        self.transcribeDelay = transcribeDelay
        self.failsPreparation = failsPreparation
        self.log = log
    }

    func prepare() async throws {
        await log.append("\(name).prepare.start")
        if prepareDelay > .zero { try await Task.sleep(for: prepareDelay) }
        if failsPreparation { throw LifecycleTestError.prepareFailed }
        await log.append("\(name).prepare.end")
    }

    func unload() async {
        await log.append("\(name).unload")
    }

    func transcribe(
        fileURL: URL,
        language: String?,
        translateToEnglish: Bool
    ) async throws -> String {
        await log.append("\(name).transcribe.start")
        if transcribeDelay > .zero { try await Task.sleep(for: transcribeDelay) }
        await log.append("\(name).transcribe.end")
        return "test"
    }
}
