import Foundation
import Testing
@testable import VoicrTranscription

@Suite("WhisperVariant")
struct WhisperVariantTests {

    @Test("Catalog is the four options Voicr 3.0 ships")
    func catalogShape() {
        #expect(WhisperVariant.all.count == 4)
        #expect(WhisperVariant.all.map(\.id) == [
            "whisper-small.en",
            "whisper-medium.en",
            "whisper-small",
            "whisper-large-v3-turbo",
        ])
    }

    @Test("Ids and HuggingFace folder names are unique")
    func idsAreUnique() {
        #expect(Set(WhisperVariant.all.map(\.id)).count == WhisperVariant.all.count)
        #expect(Set(WhisperVariant.all.map(\.whisperKitVariant)).count == WhisperVariant.all.count)
    }

    @Test("Two English-only and two multilingual variants")
    func coverageSplit() {
        #expect(WhisperVariant.all.filter(\.isEnglishOnly).count == 2)
        #expect(WhisperVariant.all.filter { !$0.isEnglishOnly }.count == 2)
    }

    @Test("byID resolves catalog members and rejects strangers")
    func lookup() {
        #expect(WhisperVariant.byID("whisper-small") == .small)
        #expect(WhisperVariant.byID("whisper-base.en") == nil)
        #expect(WhisperVariant.byID("") == nil)
    }

    @Test("The default id is a real catalog member")
    func defaultIDIsValid() {
        #expect(WhisperVariant.byID(WhisperVariant.defaultID) != nil)
    }

    @Test("Only Large Turbo is RAM-gated, and it hides below 16 GB")
    func ramGating() {
        #expect(WhisperVariant.all.filter(\.requiresHighRAM) == [.largeV3Turbo])
        #expect(WhisperVariant.eligible(highRAM: false).count == 3)
        #expect(!WhisperVariant.eligible(highRAM: false).contains(.largeV3Turbo))
        #expect(WhisperVariant.eligible(highRAM: true).count == 4)
    }

    @Test("Hardware default follows locale, never picks a heavy model")
    func hardwareDefault() {
        #expect(WhisperVariant.hardwareDefault(highRAM: false, englishLocale: true) == .smallEn)
        #expect(WhisperVariant.hardwareDefault(highRAM: false, englishLocale: false) == .small)
        // Even on a big Mac the default stays small — latency, not capability,
        // is the binding constraint for hold-to-dictate.
        #expect(WhisperVariant.hardwareDefault(highRAM: true, englishLocale: true) == .smallEn)
        #expect(WhisperVariant.hardwareDefault(highRAM: true, englishLocale: false) == .small)
    }

    @Test("Every variant declares a plausible download size")
    func sizesArePlausible() {
        for variant in WhisperVariant.all {
            #expect(variant.approximateBytes > 100_000_000)
            #expect(variant.approximateBytes < 5_000_000_000)
        }
    }
}
