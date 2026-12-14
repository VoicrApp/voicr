import Foundation
import Testing
@testable import VoicrCore

@Suite("EngineError")
struct EngineErrorTests {
    @Test("Every typed case retains and compares its payload")
    func payloadEquality() {
        let cases: [EngineError] = [
            .modelNotDownloaded(variant: "small.en"),
            .engineUnavailable(engine: "Whisper", reason: "load failed"),
            .localeUnsupported(locale: "de-DE"),
            .needsNewerOS(minimum: "26.0"),
            .emptyResult,
            .transcriptionFailed(reason: "decode failed"),
        ]

        for error in cases {
            #expect(error == error)
        }

        #expect(
            EngineError.modelNotDownloaded(variant: "small.en")
                != .modelNotDownloaded(variant: "medium.en")
        )
        #expect(
            EngineError.engineUnavailable(engine: "Apple", reason: "one")
                != .engineUnavailable(engine: "Apple", reason: "two")
        )
        #expect(
            EngineError.transcriptionFailed(reason: "decode failed")
                != .emptyResult
        )
    }

    @Test("Errors can cross concurrency boundaries")
    func errorsAreSendable() {
        func acceptsSendable<T: Sendable>(_ value: T) {}

        acceptsSendable(EngineError.modelNotDownloaded(variant: "small"))
        acceptsSendable(EngineError.engineUnavailable(engine: "Apple", reason: "offline"))
        acceptsSendable(EngineError.localeUnsupported(locale: "xx-XX"))
        acceptsSendable(EngineError.needsNewerOS(minimum: "26.0"))
        acceptsSendable(EngineError.emptyResult)
        acceptsSendable(EngineError.transcriptionFailed(reason: "failed"))
    }
}

@Suite("SystemProfile")
struct SystemProfileTests {
    @Test("Physical memory values are positive and internally consistent")
    func memoryValues() {
        let bytes = SystemProfile.physicalMemoryBytes
        #expect(bytes > 0)
        #expect(
            abs(SystemProfile.physicalRAMGB - Double(bytes) / 1_000_000_000)
                < 0.000_001
        )
    }

    @Test("High-RAM classification uses the documented threshold")
    func highRAMThreshold() {
        #expect(
            SystemProfile.hasHighRAM
                == (SystemProfile.physicalMemoryBytes >= 15_000_000_000)
        )
    }

    @Test("English classification follows the current locale language")
    func englishLocaleClassification() {
        let expected = Locale.current.language.languageCode?.identifier == "en"
        #expect(SystemProfile.isEnglishLocale == expected)
    }

    @Test("Locale display name is always usable UI text")
    func localeDisplayName() {
        #expect(
            !SystemProfile.localeDisplayName
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty
        )
    }

    @Test("macOS 26 capability matches runtime availability")
    func macOSAvailability() {
        let expected: Bool
        if #available(macOS 26, *) {
            expected = true
        } else {
            expected = false
        }
        #expect(SystemProfile.hasMacOS26 == expected)
    }
}
