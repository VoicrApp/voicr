import Foundation
// AVAudioFile predates Sendable; each instance is transferred to exactly one
// analyzer task and is never read elsewhere.
@preconcurrency import AVFoundation
import Speech
import VoicrCore

/// One-shot file transcription through macOS 26's `SpeechAnalyzer` +
/// `SpeechTranscriber`.
///
/// Uses SpeechAnalyzer's file-native input path so the framework owns audio
/// conversion and sample timing. Only final results are requested (no volatile
/// reporting): Voicr has nothing to show mid-transcription.
///
/// No translation (Apple's engine cannot) and no auto-detection (it is
/// locale-bound per session, and 3.0 dropped auto-detect anyway).
@available(macOS 26, *)
public actor AppleSpeechFileTranscriber: FileTranscriber {
    /// The language code the router resolved from the user's selection.
    private let languageCode: String
    /// The exact reservation returned by AssetInventory. It can differ from the
    /// requested regional locale and is needed to release the asset correctly.
    private var reservedLocale: Locale?

    public init(languageCode: String) {
        self.languageCode = languageCode
    }

    /// Reserves and installs the locale's assets so the first dictation doesn't
    /// pay for a download. Throws `.localeUnsupported` if Apple can't handle the
    /// language.
    public func prepare() async throws {
        guard let locale = await AppleSpeechEngine.preferredLocale(forLanguageCode: languageCode) else {
            throw EngineError.localeUnsupported(locale: languageCode)
        }
        try await prepare(locale: locale)
    }

    public func unload() async {
        guard let reservedLocale else { return }
        self.reservedLocale = nil
        await AppleSpeechEngine.release(reservedLocale: reservedLocale)
    }

    public func transcribe(
        fileURL: URL,
        language: String?,
        translateToEnglish: Bool
    ) async throws -> String {
        // The per-call language wins over the instance's, so a stale cached
        // transcriber can never transcribe in the wrong language. `nil` keeps
        // the instance's own code (auto-detect doesn't exist here).
        let requested = language ?? languageCode
        guard let locale = await AppleSpeechEngine.preferredLocale(forLanguageCode: requested) else {
            throw EngineError.localeUnsupported(locale: requested)
        }
        try await prepare(locale: locale)

        if translateToEnglish {
            VoicrLog.transcription.notice(
                "Apple Speech cannot translate — transcribing in \(locale.identifier(.bcp47), privacy: .public) instead"
            )
        }

        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: fileURL)
        } catch {
            throw EngineError.transcriptionFailed(reason: "Could not open recording: \(error.localizedDescription)")
        }

        // Final results only — `reportingOptions: []` means no volatile updates.
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [],
            attributeOptions: []
        )
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let started = Date()
        let localeID = locale.identifier(.bcp47)
        let format = file.processingFormat
        let duration = format.sampleRate > 0
            ? Double(file.length) / format.sampleRate
            : 0
        VoicrLog.transcription.info("""
            Apple Speech decode setup locale=\(localeID, privacy: .public) \
            file=\(fileURL.lastPathComponent, privacy: .public) duration=\(String(format: "%.2f", duration), privacy: .public)s \
            sampleRate=\(String(format: "%.0f", format.sampleRate), privacy: .public) channels=\(format.channelCount, privacy: .public)
            """)

        do {
            VoicrLog.transcription.info(
                "Apple Speech analyzer preparing locale=\(localeID, privacy: .public)"
            )
            try await analyzer.prepareToAnalyze(in: nil)
            VoicrLog.transcription.info(
                "Apple Speech analyzer prepared locale=\(localeID, privacy: .public)"
            )
        } catch {
            logFailure(error, stage: "prepare analyzer", localeID: localeID)
            throw EngineError.engineUnavailable(engine: "Apple Speech", reason: error.localizedDescription)
        }

        // File analysis and result delivery are decoupled. Consume results while
        // the analyzer reads, converts, and time-codes the file internally.
        let analysis = Task {
            VoicrLog.transcription.info(
                "Apple Speech analyzer reading file locale=\(localeID, privacy: .public)"
            )
            let lastSampleTime = try await analyzer.analyzeSequence(from: file)
            if let lastSampleTime {
                VoicrLog.transcription.info(
                    "Apple Speech file consumed locale=\(localeID, privacy: .public) lastSampleSeconds=\(String(format: "%.3f", lastSampleTime.seconds), privacy: .public); finalizing"
                )
                try await analyzer.finalizeAndFinish(through: lastSampleTime)
            } else {
                VoicrLog.transcription.notice(
                    "Apple Speech file contained no samples locale=\(localeID, privacy: .public)"
                )
                await analyzer.cancelAndFinishNow()
            }
            VoicrLog.transcription.info(
                "Apple Speech analyzer finished locale=\(localeID, privacy: .public)"
            )
        }

        var pieces: [String] = []
        do {
            for try await result in transcriber.results {
                let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { pieces.append(text) }
            }
            try await analysis.value
        } catch {
            analysis.cancel()
            await analyzer.cancelAndFinishNow()
            _ = try? await analysis.value
            logFailure(error, stage: "analyze file", localeID: localeID)
            throw EngineError.transcriptionFailed(reason: error.localizedDescription)
        }

        let transcript = pieces.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let elapsed = Date().timeIntervalSince(started)
        VoicrLog.transcription.info("""
            Apple Speech transcribed in \(String(format: "%.2f", elapsed), privacy: .public)s \
            (\(transcript.count, privacy: .public) chars, \(pieces.count, privacy: .public) results, locale \(localeID, privacy: .public))
            """)
        return transcript
    }

    private func prepare(locale: Locale) async throws {
        if let reservedLocale,
           reservedLocale.language.languageCode == locale.language.languageCode {
            VoicrLog.transcription.debug(
                "Apple Speech reservation cache hit locale=\(reservedLocale.identifier(.bcp47), privacy: .public)"
            )
            return
        }

        if let reservedLocale {
            self.reservedLocale = nil
            await AppleSpeechEngine.release(reservedLocale: reservedLocale)
        }
        self.reservedLocale = try await AppleSpeechEngine.reserveAndEnsureInstalled(locale: locale)
    }

    private func logFailure(_ error: Error, stage: String, localeID: String) {
        let nsError = error as NSError
        VoicrLog.transcription.error("""
            Apple Speech \(stage, privacy: .public) failed locale=\(localeID, privacy: .public) \
            domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public) \
            description=\(nsError.localizedDescription, privacy: .public) \
            details=\(String(describing: error), privacy: .public)
            """)
    }
}
