import Foundation

/// Pure logic extracted from LanguagePickerSheet for testability
enum LanguageFilterHelper {

    /// Filters languages by search query matching name, native name, or code
    static func filter(languages: [SupportedLanguage], query: String) -> [SupportedLanguage] {
        if query.isEmpty {
            return languages
        }
        let lowered = query.lowercased()
        return languages.filter {
            $0.name.lowercased().contains(lowered) ||
            $0.nativeName.lowercased().contains(lowered) ||
            $0.code.lowercased().contains(lowered)
        }
    }
}
