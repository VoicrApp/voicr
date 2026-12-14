import Foundation
import SwiftData

enum WindowPosition: String, Codable, CaseIterable {
    case center
    case nearCursor
    case topRight
    case bottomRight
}

enum AppTheme: String, Codable, CaseIterable {
    case system
    case light
    case dark

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

enum DefaultPromptValidation {
    static let maxLength = 500

    /// Uses Swift `Character` boundaries, so composed characters such as emoji
    /// are never split while enforcing the same count shown in Settings.
    static func clamped(_ prompt: String) -> String {
        String(prompt.prefix(maxLength))
    }
}

@Model
final class AppSettings {
    var language: String
    var recentLanguages: [String]
    private(set) var defaultPrompt: String
    var activationKey: String
    /// Legacy field retained for SwiftData compatibility. Recording duration is
    /// unlimited and this value is no longer enforced.
    var maxRecordingDuration: Int
    var audioFeedback: Bool
    var launchAtLogin: Bool
    var resultsWindowPositionRaw: String
    var themeRaw: String
    var onboardingCompleted: Bool
    var skipPolishingForDefault: Bool = true
    var autoCopyToClipboard: Bool = true
    var muteAudioWhileRecording: Bool = true
    var snippetsEnabled: Bool = true

    var resultsWindowPosition: WindowPosition {
        get { WindowPosition(rawValue: resultsWindowPositionRaw) ?? .center }
        set { resultsWindowPositionRaw = newValue.rawValue }
    }

    var theme: AppTheme {
        get { AppTheme(rawValue: themeRaw) ?? .system }
        set { themeRaw = newValue.rawValue }
    }

    init(
        language: String = AppSettings.detectSystemLanguage(),
        recentLanguages: [String] = [],
        defaultPrompt: String = "Rewrite this clearly and professionally",
        activationKey: String = "fn",
        maxRecordingDuration: Int = 180,
        audioFeedback: Bool = true,
        launchAtLogin: Bool = false,
        resultsWindowPosition: WindowPosition = .center,
        theme: AppTheme = .system,
        onboardingCompleted: Bool = false,
        skipPolishingForDefault: Bool = true,
        autoCopyToClipboard: Bool = true,
        muteAudioWhileRecording: Bool = true,
        snippetsEnabled: Bool = true
    ) {
        self.language = language
        self.recentLanguages = recentLanguages
        self.defaultPrompt = DefaultPromptValidation.clamped(defaultPrompt)
        self.activationKey = activationKey
        self.maxRecordingDuration = maxRecordingDuration
        self.audioFeedback = audioFeedback
        self.launchAtLogin = launchAtLogin
        self.resultsWindowPositionRaw = resultsWindowPosition.rawValue
        self.themeRaw = theme.rawValue
        self.onboardingCompleted = onboardingCompleted
        self.skipPolishingForDefault = skipPolishingForDefault
        self.autoCopyToClipboard = autoCopyToClipboard
        self.muteAudioWhileRecording = muteAudioWhileRecording
        self.snippetsEnabled = snippetsEnabled
    }

    // MARK: - Resolve (get-or-create with fault recovery)

    /// Returns a valid AppSettings from the context, creating one if missing or corrupted.
    @MainActor
    static func resolve(in context: ModelContext) -> AppSettings {
        do {
            let existing = try context.fetch(FetchDescriptor<AppSettings>())
            if let settings = existing.first {
                // Touch a property to trigger fault fulfillment — if the backing
                // row is gone (e.g. after a schema-incompatible update) this throws.
                _ = settings.language
                var needsSave = settings.migrateLegacyAutoLanguage()
                if settings.normalizeDefaultPrompt() {
                    needsSave = true
                    Log.settings.info("Trimmed an oversized saved default prompt to \(DefaultPromptValidation.maxLength) characters")
                }
                if needsSave {
                    try? context.save()
                }
                return settings
            }
        } catch {
            Log.app.error("AppSettings corrupted, will recreate: \(error)")
            // Clean up any broken objects
            if let broken = try? context.fetch(FetchDescriptor<AppSettings>()) {
                for obj in broken { context.delete(obj) }
            }
        }
        let fresh = AppSettings()
        context.insert(fresh)
        do {
            try context.save()
        } catch {
            Log.app.error("AppSettings.resolve: failed to save fresh settings - \(error)")
        }
        return fresh
    }

    // MARK: - Language Detection

    static func detectSystemLanguage() -> String {
        let systemLang = Locale.preferredLanguages.first?
            .components(separatedBy: "-").first ?? "en"

        return SupportedLanguage.allCodes.contains(systemLang) ? systemLang : "en"
    }

    // MARK: - Recent Languages

    func addRecentLanguage(_ code: String) {
        // Remove if already exists
        recentLanguages.removeAll { $0 == code }
        // Insert at beginning
        recentLanguages.insert(code, at: 0)
        // Keep only 5 most recent
        if recentLanguages.count > 5 {
            recentLanguages = Array(recentLanguages.prefix(5))
        }
    }

    func updateLanguage(_ code: String) {
        language = code
        addRecentLanguage(code)
    }

    // MARK: - Default Prompt

    /// Updates the default prompt while preserving the persisted 500-character
    /// invariant. Returns true when the stored value changed.
    @discardableResult
    func updateDefaultPrompt(_ prompt: String) -> Bool {
        let clamped = DefaultPromptValidation.clamped(prompt)
        guard clamped != defaultPrompt else { return false }
        defaultPrompt = clamped
        return true
    }

    /// Repairs values saved by releases that did not enforce the limit.
    @discardableResult
    private func normalizeDefaultPrompt() -> Bool {
        updateDefaultPrompt(defaultPrompt)
    }

    // MARK: - Legacy migration

    /// The 2.x "auto" language sentinel no longer exists — 3.0 dropped
    /// auto-detection, because on short dictation Whisper guesses the language
    /// wrong often enough to be worse than a fixed choice, and Apple's engine
    /// can't detect at all.
    ///
    /// An install upgrading from 2.x can still have `"auto"` stored (in
    /// `language` or in `recentLanguages`), which would otherwise reach the
    /// engine as an invalid code. Rewrite it to the system language once.
    @discardableResult
    func migrateLegacyAutoLanguage() -> Bool {
        let legacyCode = "auto"
        var changed = false

        if language == legacyCode {
            language = AppSettings.detectSystemLanguage()
            changed = true
            Log.settings.info("Migrated legacy 'auto' language to \(self.language, privacy: .public)")
        }
        if recentLanguages.contains(legacyCode) {
            recentLanguages.removeAll { $0 == legacyCode }
            changed = true
        }
        return changed
    }
}

// MARK: - Supported Languages

struct SupportedLanguage: Identifiable {
    let code: String
    let name: String
    let nativeName: String

    var id: String { code }

    static let all: [SupportedLanguage] = [
        SupportedLanguage(code: "af", name: "Afrikaans", nativeName: "Afrikaans"),
        SupportedLanguage(code: "sq", name: "Albanian", nativeName: "Shqip"),
        SupportedLanguage(code: "am", name: "Amharic", nativeName: "አማርኛ"),
        SupportedLanguage(code: "ar", name: "Arabic", nativeName: "العربية"),
        SupportedLanguage(code: "hy", name: "Armenian", nativeName: "Հայերեն"),
        SupportedLanguage(code: "as", name: "Assamese", nativeName: "অসমীয়া"),
        SupportedLanguage(code: "az", name: "Azerbaijani", nativeName: "Azərbaycan"),
        SupportedLanguage(code: "ba", name: "Bashkir", nativeName: "Башҡорт"),
        SupportedLanguage(code: "eu", name: "Basque", nativeName: "Euskara"),
        SupportedLanguage(code: "be", name: "Belarusian", nativeName: "Беларуская"),
        SupportedLanguage(code: "bn", name: "Bengali", nativeName: "বাংলা"),
        SupportedLanguage(code: "bs", name: "Bosnian", nativeName: "Bosanski"),
        SupportedLanguage(code: "br", name: "Breton", nativeName: "Brezhoneg"),
        SupportedLanguage(code: "bg", name: "Bulgarian", nativeName: "Български"),
        SupportedLanguage(code: "my", name: "Burmese", nativeName: "မြန်မာ"),
        SupportedLanguage(code: "yue", name: "Cantonese", nativeName: "粵語"),
        SupportedLanguage(code: "ca", name: "Catalan", nativeName: "Català"),
        SupportedLanguage(code: "zh", name: "Chinese", nativeName: "中文"),
        SupportedLanguage(code: "hr", name: "Croatian", nativeName: "Hrvatski"),
        SupportedLanguage(code: "cs", name: "Czech", nativeName: "Čeština"),
        SupportedLanguage(code: "da", name: "Danish", nativeName: "Dansk"),
        SupportedLanguage(code: "nl", name: "Dutch", nativeName: "Nederlands"),
        SupportedLanguage(code: "en", name: "English", nativeName: "English"),
        SupportedLanguage(code: "et", name: "Estonian", nativeName: "Eesti"),
        SupportedLanguage(code: "fo", name: "Faroese", nativeName: "Føroyskt"),
        SupportedLanguage(code: "fi", name: "Finnish", nativeName: "Suomi"),
        SupportedLanguage(code: "fr", name: "French", nativeName: "Français"),
        SupportedLanguage(code: "gl", name: "Galician", nativeName: "Galego"),
        SupportedLanguage(code: "ka", name: "Georgian", nativeName: "ქართული"),
        SupportedLanguage(code: "de", name: "German", nativeName: "Deutsch"),
        SupportedLanguage(code: "el", name: "Greek", nativeName: "Ελληνικά"),
        SupportedLanguage(code: "gu", name: "Gujarati", nativeName: "ગુજરાતી"),
        SupportedLanguage(code: "ht", name: "Haitian Creole", nativeName: "Kreyòl Ayisyen"),
        SupportedLanguage(code: "ha", name: "Hausa", nativeName: "Hausa"),
        SupportedLanguage(code: "haw", name: "Hawaiian", nativeName: "ʻŌlelo Hawaiʻi"),
        SupportedLanguage(code: "he", name: "Hebrew", nativeName: "עברית"),
        SupportedLanguage(code: "hi", name: "Hindi", nativeName: "हिन्दी"),
        SupportedLanguage(code: "hu", name: "Hungarian", nativeName: "Magyar"),
        SupportedLanguage(code: "is", name: "Icelandic", nativeName: "Íslenska"),
        SupportedLanguage(code: "id", name: "Indonesian", nativeName: "Bahasa Indonesia"),
        SupportedLanguage(code: "it", name: "Italian", nativeName: "Italiano"),
        SupportedLanguage(code: "ja", name: "Japanese", nativeName: "日本語"),
        SupportedLanguage(code: "jv", name: "Javanese", nativeName: "Basa Jawa"),
        SupportedLanguage(code: "kn", name: "Kannada", nativeName: "ಕನ್ನಡ"),
        SupportedLanguage(code: "kk", name: "Kazakh", nativeName: "Қазақша"),
        SupportedLanguage(code: "km", name: "Khmer", nativeName: "ខ្មែរ"),
        SupportedLanguage(code: "ko", name: "Korean", nativeName: "한국어"),
        SupportedLanguage(code: "lo", name: "Lao", nativeName: "ລາວ"),
        SupportedLanguage(code: "la", name: "Latin", nativeName: "Latina"),
        SupportedLanguage(code: "lv", name: "Latvian", nativeName: "Latviešu"),
        SupportedLanguage(code: "ln", name: "Lingala", nativeName: "Lingála"),
        SupportedLanguage(code: "lt", name: "Lithuanian", nativeName: "Lietuvių"),
        SupportedLanguage(code: "lb", name: "Luxembourgish", nativeName: "Lëtzebuergesch"),
        SupportedLanguage(code: "mk", name: "Macedonian", nativeName: "Македонски"),
        SupportedLanguage(code: "mg", name: "Malagasy", nativeName: "Malagasy"),
        SupportedLanguage(code: "ms", name: "Malay", nativeName: "Bahasa Melayu"),
        SupportedLanguage(code: "ml", name: "Malayalam", nativeName: "മലയാളം"),
        SupportedLanguage(code: "mt", name: "Maltese", nativeName: "Malti"),
        SupportedLanguage(code: "mi", name: "Maori", nativeName: "Te Reo Māori"),
        SupportedLanguage(code: "mr", name: "Marathi", nativeName: "मराठी"),
        SupportedLanguage(code: "mn", name: "Mongolian", nativeName: "Монгол"),
        SupportedLanguage(code: "ne", name: "Nepali", nativeName: "नेपाली"),
        SupportedLanguage(code: "no", name: "Norwegian", nativeName: "Norsk"),
        SupportedLanguage(code: "nn", name: "Nynorsk", nativeName: "Nynorsk"),
        SupportedLanguage(code: "oc", name: "Occitan", nativeName: "Occitan"),
        SupportedLanguage(code: "ps", name: "Pashto", nativeName: "پښتو"),
        SupportedLanguage(code: "fa", name: "Persian", nativeName: "فارسی"),
        SupportedLanguage(code: "pl", name: "Polish", nativeName: "Polski"),
        SupportedLanguage(code: "pt", name: "Portuguese", nativeName: "Português"),
        SupportedLanguage(code: "pa", name: "Punjabi", nativeName: "ਪੰਜਾਬੀ"),
        SupportedLanguage(code: "ro", name: "Romanian", nativeName: "Română"),
        SupportedLanguage(code: "ru", name: "Russian", nativeName: "Русский"),
        SupportedLanguage(code: "sa", name: "Sanskrit", nativeName: "संस्कृतम्"),
        SupportedLanguage(code: "sr", name: "Serbian", nativeName: "Српски"),
        SupportedLanguage(code: "sn", name: "Shona", nativeName: "ChiShona"),
        SupportedLanguage(code: "sd", name: "Sindhi", nativeName: "سنڌي"),
        SupportedLanguage(code: "si", name: "Sinhala", nativeName: "සිංහල"),
        SupportedLanguage(code: "sk", name: "Slovak", nativeName: "Slovenčina"),
        SupportedLanguage(code: "sl", name: "Slovenian", nativeName: "Slovenščina"),
        SupportedLanguage(code: "so", name: "Somali", nativeName: "Soomaali"),
        SupportedLanguage(code: "es", name: "Spanish", nativeName: "Español"),
        SupportedLanguage(code: "su", name: "Sundanese", nativeName: "Basa Sunda"),
        SupportedLanguage(code: "sw", name: "Swahili", nativeName: "Kiswahili"),
        SupportedLanguage(code: "sv", name: "Swedish", nativeName: "Svenska"),
        SupportedLanguage(code: "tl", name: "Tagalog", nativeName: "Tagalog"),
        SupportedLanguage(code: "tg", name: "Tajik", nativeName: "Тоҷикӣ"),
        SupportedLanguage(code: "ta", name: "Tamil", nativeName: "தமிழ்"),
        SupportedLanguage(code: "tt", name: "Tatar", nativeName: "Татарча"),
        SupportedLanguage(code: "te", name: "Telugu", nativeName: "తెలుగు"),
        SupportedLanguage(code: "th", name: "Thai", nativeName: "ไทย"),
        SupportedLanguage(code: "bo", name: "Tibetan", nativeName: "བོད་སྐད"),
        SupportedLanguage(code: "tr", name: "Turkish", nativeName: "Türkçe"),
        SupportedLanguage(code: "tk", name: "Turkmen", nativeName: "Türkmen"),
        SupportedLanguage(code: "uk", name: "Ukrainian", nativeName: "Українська"),
        SupportedLanguage(code: "ur", name: "Urdu", nativeName: "اردو"),
        SupportedLanguage(code: "uz", name: "Uzbek", nativeName: "Oʻzbek"),
        SupportedLanguage(code: "vi", name: "Vietnamese", nativeName: "Tiếng Việt"),
        SupportedLanguage(code: "cy", name: "Welsh", nativeName: "Cymraeg"),
        SupportedLanguage(code: "yi", name: "Yiddish", nativeName: "ייִדיש"),
        SupportedLanguage(code: "yo", name: "Yoruba", nativeName: "Yorùbá"),
    ]

    static let allCodes: Set<String> = Set(all.map { $0.code })

    static func find(byCode code: String) -> SupportedLanguage? {
        all.first { $0.code == code }
    }
}
