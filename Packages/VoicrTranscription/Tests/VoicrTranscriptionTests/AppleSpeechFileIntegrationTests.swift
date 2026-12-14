import Foundation
import Testing
@testable import VoicrTranscription

/// Opt-in because it uses the real macOS Speech service and an installed locale
/// asset. Run with `VOICR_APPLE_SPEECH_TEST_FILE=/path/to/recording.m4a` when a
/// real recording needs to exercise Apple's end-to-end file path.
@Suite("Apple Speech file integration", .serialized)
struct AppleSpeechFileIntegrationTests {
    @Test("Transcribes a real file through SpeechAnalyzer")
    @available(macOS 26, *)
    func transcribesRealFileWhenProvided() async throws {
        guard let path = ProcessInfo.processInfo.environment["VOICR_APPLE_SPEECH_TEST_FILE"],
              !path.isEmpty else {
            return
        }

        let transcriber = AppleSpeechFileTranscriber(languageCode: "en")
        let transcript: String
        do {
            try await transcriber.prepare()
            transcript = try await transcriber.transcribe(
                fileURL: URL(fileURLWithPath: path),
                language: "en",
                translateToEnglish: false
            )
        } catch {
            await transcriber.unload()
            throw error
        }
        await transcriber.unload()

        #expect(!transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
