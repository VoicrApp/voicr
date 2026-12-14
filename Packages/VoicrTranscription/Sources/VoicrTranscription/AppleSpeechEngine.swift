import Foundation
import Speech
import VoicrCore

/// Thin wrapper over macOS 26's `SpeechTranscriber`: which locales it can
/// handle, and installing their assets.
///
/// Ported from MeetingMemo's `AppleSpeechEngine`, plus the language-code
/// collapse the picker needs.
public enum AppleSpeechEngine {
    /// Whether `SpeechTranscriber` can transcribe `locale` — possibly after an
    /// asset download. Always `false` below macOS 26.
    public static func supports(locale: Locale = .current) async -> Bool {
        guard #available(macOS 26, *) else { return false }
        let supported = await SpeechTranscriber.supportedLocales
        return resolvedLocale(for: locale, in: supported) != nil
    }

    /// The unique ISO-639-1 language codes Apple's engine supports, collapsed
    /// from its BCP-47 locale list (`en-US`/`en-GB` → `en`). Empty below
    /// macOS 26. Cached after the first call — the framework query is not free
    /// and the answer only changes with an OS update.
    public static func supportedLanguageCodes() async -> Set<String> {
        if let cached = await SupportedLocaleCache.shared.cachedCodes { return cached }
        guard #available(macOS 26, *) else {
            await SupportedLocaleCache.shared.store([])
            return []
        }
        let codes = Set(
            await SpeechTranscriber.supportedLocales
                .compactMap { $0.language.languageCode?.identifier }
        )
        await SupportedLocaleCache.shared.store(codes)
        return codes
    }

    /// Every supported locale whose language code is `code`, e.g. `"en"` →
    /// `[en-US, en-GB, en-AU, …]`. Used to pick a concrete locale to transcribe
    /// in once the user has chosen a language.
    public static func locales(forLanguageCode code: String) async -> [Locale] {
        guard #available(macOS 26, *) else { return [] }
        return await SpeechTranscriber.supportedLocales
            .filter { $0.language.languageCode?.identifier == code }
    }

    /// The concrete locale to transcribe a given language code in: the Mac's own
    /// regional variant when it matches the language, otherwise the first
    /// supported variant. `nil` when the language isn't supported at all.
    public static func preferredLocale(forLanguageCode code: String) async -> Locale? {
        let candidates = await locales(forLanguageCode: code)
        guard !candidates.isEmpty else { return nil }
        let currentID = Locale.current.identifier(.bcp47)
        if let exact = candidates.first(where: { $0.identifier(.bcp47) == currentID }) {
            return exact
        }
        return candidates.first
    }

    /// Reserves `locale` for this app and ensures its transcription assets are
    /// installed, downloading them if needed. Apple requires the reservation
    /// before a locale-dependent module can use the asset; installation alone
    /// is not sufficient.
    ///
    /// - Returns: The concrete locale in `AssetInventory.reservedLocales`. This
    ///   can be a regional variant of the requested locale and must be retained
    ///   so it can later be passed to `release(reservedLocale:)`.
    public static func reserveAndEnsureInstalled(locale: Locale = .current) async throws -> Locale {
        guard #available(macOS 26, *) else {
            throw EngineError.needsNewerOS(minimum: "26.0")
        }
        let supported = await SpeechTranscriber.supportedLocales
        guard let resolved = resolvedLocale(for: locale, in: supported) else {
            throw EngineError.localeUnsupported(locale: locale.identifier(.bcp47))
        }

        let resolvedID = resolved.identifier(.bcp47)
        let transcriber = SpeechTranscriber(
            locale: resolved,
            transcriptionOptions: [],
            reportingOptions: [],
            attributeOptions: []
        )

        let addedReservation: Bool
        do {
            addedReservation = try await AssetInventory.reserve(locale: resolved)
        } catch {
            throw EngineError.engineUnavailable(
                engine: "Apple Speech",
                reason: "Could not reserve \(resolvedID): \(error.localizedDescription)"
            )
        }

        let reservations = await AssetInventory.reservedLocales
        let reservedLocale = resolvedLocale(for: resolved, in: reservations) ?? resolved
        let reservedID = reservedLocale.identifier(.bcp47)
        VoicrLog.transcription.info(
            "Apple Speech asset reservation ready requested=\(resolvedID, privacy: .public) reserved=\(reservedID, privacy: .public) newlyAdded=\(addedReservation, privacy: .public)"
        )

        let status = await AssetInventory.status(forModules: [transcriber])
        VoicrLog.transcription.info(
            "Apple Speech asset status locale=\(resolvedID, privacy: .public) status=\(String(describing: status), privacy: .public)"
        )

        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                VoicrLog.transcription.notice(
                    "Apple Speech asset download started locale=\(resolvedID, privacy: .public)"
                )
                try await request.downloadAndInstall()
                VoicrLog.transcription.info(
                    "Apple Speech asset download completed locale=\(resolvedID, privacy: .public)"
                )
            }
        } catch {
            if addedReservation {
                _ = await AssetInventory.release(reservedLocale: reservedLocale)
            }
            throw EngineError.engineUnavailable(
                engine: "Apple Speech",
                reason: error.localizedDescription
            )
        }

        return reservedLocale
    }

    /// Releases a locale reservation when Apple Speech is no longer the active
    /// engine (or its language changes).
    public static func release(reservedLocale: Locale) async {
        guard #available(macOS 26, *) else { return }
        let identifier = reservedLocale.identifier(.bcp47)
        let released = await AssetInventory.release(reservedLocale: reservedLocale)
        VoicrLog.transcription.info(
            "Apple Speech asset reservation release locale=\(identifier, privacy: .public) released=\(released, privacy: .public)"
        )
    }

    /// The supported locale best matching `locale`: exact BCP-47 first, then the
    /// first supported locale sharing the same language code (so an
    /// English-language Mac in a non-US region still resolves to `en-US`).
    @available(macOS 26, *)
    static func resolvedLocale(for locale: Locale, in supported: [Locale]) -> Locale? {
        let bcp47 = locale.identifier(.bcp47)
        if let exact = supported.first(where: { $0.identifier(.bcp47) == bcp47 }) {
            return exact
        }
        guard let language = locale.language.languageCode?.identifier else { return nil }
        return supported.first { $0.language.languageCode?.identifier == language }
    }
}

/// Caches the collapsed supported-language set for the process lifetime.
private actor SupportedLocaleCache {
    static let shared = SupportedLocaleCache()

    private(set) var cachedCodes: Set<String>?

    func store(_ codes: Set<String>) {
        cachedCodes = codes
    }
}
