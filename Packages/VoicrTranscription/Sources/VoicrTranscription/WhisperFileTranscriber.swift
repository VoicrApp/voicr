import Foundation
import WhisperKit
import VoicrCore

/// `WhisperKit` isn't declared `Sendable` upstream. It is only ever touched from
/// inside this actor's isolation, so the `@unchecked` claim is sound — the actor
/// serializes access. The retroactive conformance lives here so the rest of the
/// codebase never accidentally relies on it.
extension WhisperKit: @retroactive @unchecked Sendable {}

/// One-shot file transcription through WhisperKit.
///
/// Deliberately much simpler than MeetingMemo's `WhisperKitAdapter`: Voicr has a
/// complete recording on disk before transcription starts, so there is no VAD
/// chunker, no carry-over window and no timestamp bookkeeping — just decode the
/// file, run the model once, clean the text.
///
/// The instance owns a loaded model and is meant to be kept alive between
/// dictations by `TranscriptionRuntime`; loading is the expensive part.
public actor WhisperFileTranscriber: FileTranscriber {
    public let variant: WhisperVariant

    private var whisper: WhisperKit?

    public init(variant: WhisperVariant) {
        self.variant = variant
    }

    /// Whether the model is loaded and ready to transcribe with no further wait.
    public var isPrepared: Bool { whisper != nil }

    /// Loads the model. Idempotent — startup, onboarding verification and the
    /// transcription fallback can all call it without duplicating the load.
    public func prepare() async throws {
        guard whisper == nil else {
            VoicrLog.transcription.debug(
                "Whisper.prepare cache hit variant=\(self.variant.id, privacy: .public)"
            )
            return
        }
        guard WhisperModelManager.isDownloaded(variant: variant.whisperKitVariant) else {
            throw EngineError.modelNotDownloaded(variant: variant.whisperKitVariant)
        }

        let started = Date()
        let folder = WhisperModelManager.modelFolder(variant.whisperKitVariant)
        VoicrLog.transcription.info(
            "Whisper.prepare starting variant=\(self.variant.id, privacy: .public) folder=\(folder.path, privacy: .public) prewarm=true load=true download=false"
        )
        let heartbeat = Task.detached(priority: .utility) { [variantID = variant.id] in
            var elapsed = 0
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(10))
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                elapsed += 10
                VoicrLog.transcription.notice(
                    "Whisper.prepare still loading variant=\(variantID, privacy: .public) elapsed=\(elapsed)s (Core ML specialization/loading may still be running)"
                )
            }
        }
        defer { heartbeat.cancel() }
        let config = WhisperKitConfig(
            modelFolder: folder.path,
            verbose: true,
            logLevel: .info,
            prewarm: true,
            load: true,
            download: false
        )
        do {
            whisper = try await WhisperKit(config)
        } catch is CancellationError {
            VoicrLog.transcription.notice(
                "Whisper.prepare cancelled variant=\(self.variant.id, privacy: .public)"
            )
            throw CancellationError()
        } catch {
            let elapsed = Date().timeIntervalSince(started)
            VoicrLog.transcription.error(
                "Whisper.prepare failed variant=\(self.variant.id, privacy: .public) after \(String(format: "%.2f", elapsed), privacy: .public)s: \(error.localizedDescription, privacy: .public)"
            )
            throw EngineError.engineUnavailable(engine: "WhisperKit", reason: error.localizedDescription)
        }
        let elapsed = Date().timeIntervalSince(started)
        VoicrLog.transcription.info(
            "WhisperKit loaded \(self.variant.id, privacy: .public) in \(String(format: "%.2f", elapsed), privacy: .public)s"
        )
    }

    /// Releases the model when the active engine/model changes or is deleted.
    public func unload() async {
        guard whisper != nil else { return }
        whisper = nil
        VoicrLog.transcription.info("WhisperKit unloaded \(self.variant.id, privacy: .public)")
    }

    public func transcribe(
        fileURL: URL,
        language: String?,
        translateToEnglish: Bool
    ) async throws -> String {
        try await prepare()
        guard let whisper else {
            throw EngineError.engineUnavailable(engine: "WhisperKit", reason: "model not loaded")
        }

        let samples = try AudioFileLoader.loadMono16k(url: fileURL)
        guard !samples.isEmpty else { return "" }

        let options = Self.decodingOptions(
            variant: variant,
            language: language,
            translateToEnglish: translateToEnglish
        )

        let started = Date()
        let results: [TranscriptionResult]
        do {
            results = try await whisper.transcribe(audioArray: samples, decodeOptions: options)
        } catch {
            throw EngineError.transcriptionFailed(reason: error.localizedDescription)
        }
        let elapsed = Date().timeIntervalSince(started)

        let text = TranscriptTextCleaner.combine(
            segmentTexts: results.flatMap { $0.segments.map(\.text) }
        )
        let audioSeconds = Double(samples.count) / AudioFileLoader.whisperSampleRate
        VoicrLog.transcription.info("""
            WhisperKit transcribed \(String(format: "%.1f", audioSeconds), privacy: .public)s of audio \
            in \(String(format: "%.2f", elapsed), privacy: .public)s \
            (\(text.count, privacy: .public) chars)
            """)
        return text
    }

    /// Decoding options for one dictation.
    ///
    /// - English-only variants are locked to `en` with detection off — they have
    ///   no other language and no translate task.
    /// - Multilingual transcription gets the explicit selected language with
    ///   detection off. There is no selectable Auto mode in 3.0.
    /// - Automatic English translation is the one exception: English is the
    ///   output choice, so Whisper must detect the spoken source language before
    ///   running its translate task.
    static func decodingOptions(
        variant: WhisperVariant,
        language: String?,
        translateToEnglish: Bool
    ) -> DecodingOptions {
        if variant.isEnglishOnly {
            return DecodingOptions(
                verbose: false,
                task: .transcribe,
                language: "en",
                detectLanguage: false,
                withoutTimestamps: true
            )
        }
        if translateToEnglish {
            return DecodingOptions(
                verbose: false,
                task: .translate,
                language: nil,
                detectLanguage: true,
                withoutTimestamps: true
            )
        }
        let resolved = language.flatMap { WhisperLanguage.isSupported($0) ? $0 : nil }
            ?? WhisperLanguage.defaultCode
        return DecodingOptions(
            verbose: false,
            task: .transcribe,
            language: resolved,
            detectLanguage: false,
            withoutTimestamps: true
        )
    }
}
