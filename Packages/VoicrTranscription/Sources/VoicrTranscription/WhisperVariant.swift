import Foundation
import VoicrCore

/// The canonical list of WhisperKit models Voicr ships and the engineering
/// facts about each — folder name in the HuggingFace repo, approximate disk
/// size, English-only or multilingual, and whether it needs 16 GB+ RAM.
///
/// This is the single source of truth: the model picker reads `all`, the
/// router resolves variants by id, and `WhisperModelManager` derives on-disk
/// paths from `whisperKitVariant`. Adding a model means editing one place.
///
/// Ported from MeetingMemo's `WhisperVariant` with Voicr's four-option catalog:
/// small/medium English-only, plus small/large-turbo multilingual.
public struct WhisperVariant: Sendable, Hashable, Identifiable {
    /// Stable id persisted in `UserDefaults` (e.g. `"whisper-small.en"`).
    public let id: String

    /// On-disk folder name in `argmaxinc/whisperkit-coreml`. Distinct from `id`
    /// because the HuggingFace repo uses a naming convention we don't control.
    public let whisperKitVariant: String

    /// English label shown in lists. Not localized — these are product names.
    public let displayName: String

    /// Approximate on-disk size in bytes. Denominator for download progress.
    public let approximateBytes: Int64

    /// `true` for the `.en` variants (locked to English, no translation).
    public let isEnglishOnly: Bool

    /// `whisper-large-v3-turbo` is gated to ≥16 GB Macs.
    public let requiresHighRAM: Bool

    public init(
        id: String,
        whisperKitVariant: String,
        displayName: String,
        approximateBytes: Int64,
        isEnglishOnly: Bool,
        requiresHighRAM: Bool
    ) {
        self.id = id
        self.whisperKitVariant = whisperKitVariant
        self.displayName = displayName
        self.approximateBytes = approximateBytes
        self.isEnglishOnly = isEnglishOnly
        self.requiresHighRAM = requiresHighRAM
    }

    // MARK: - Canonical list

    public static let smallEn = WhisperVariant(
        id: "whisper-small.en",
        whisperKitVariant: "openai_whisper-small.en",
        displayName: "Whisper Small",
        approximateBytes: 460_000_000,
        isEnglishOnly: true,
        requiresHighRAM: false
    )

    public static let mediumEn = WhisperVariant(
        id: "whisper-medium.en",
        whisperKitVariant: "openai_whisper-medium.en",
        displayName: "Whisper Medium",
        approximateBytes: 1_500_000_000,
        isEnglishOnly: true,
        requiresHighRAM: false
    )

    public static let small = WhisperVariant(
        id: "whisper-small",
        whisperKitVariant: "openai_whisper-small",
        displayName: "Whisper Small",
        approximateBytes: 460_000_000,
        isEnglishOnly: false,
        requiresHighRAM: false
    )

    public static let largeV3Turbo = WhisperVariant(
        id: "whisper-large-v3-turbo",
        whisperKitVariant: "openai_whisper-large-v3_turbo",
        displayName: "Whisper Large Turbo",
        approximateBytes: 3_000_000_000,
        isEnglishOnly: false,
        requiresHighRAM: true
    )

    /// Display order for the picker — English-only first, then multilingual,
    /// smallest to largest within each group.
    public static let all: [WhisperVariant] = [
        .smallEn, .mediumEn, .small, .largeV3Turbo
    ]

    /// Used as the "what if nothing is stored" fallback.
    public static let defaultID = "whisper-small"

    public static func byID(_ id: String) -> WhisperVariant? {
        all.first { $0.id == id }
    }

    /// Variants this Mac is allowed to download. `largeV3Turbo` is hidden
    /// below 16 GB rather than shown broken.
    public static func eligible(highRAM: Bool = SystemProfile.hasHighRAM) -> [WhisperVariant] {
        all.filter { highRAM || !$0.requiresHighRAM }
    }

    /// Hardware- and locale-aware first-launch default:
    /// - English locale → `small.en` (fastest path to a good English result)
    /// - Non-English locale → `small` (multilingual, same size and speed)
    ///
    /// Medium and Large Turbo are never auto-selected: at Voicr's hold-to-dictate
    /// latency budget a 1.5–3 GB model is an opt-in trade, not a default.
    public static func hardwareDefault(
        highRAM: Bool = SystemProfile.hasHighRAM,
        englishLocale: Bool = SystemProfile.isEnglishLocale
    ) -> WhisperVariant {
        englishLocale ? .smallEn : .small
    }
}
