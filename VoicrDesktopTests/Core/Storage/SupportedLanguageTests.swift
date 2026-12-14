import XCTest
@testable import Voicr_Desktop

final class SupportedLanguageTests: XCTestCase {

    func testAllLanguagesCount() {
        XCTAssertEqual(SupportedLanguage.all.count, 100)
    }

    func testAllCodesMatchAllLanguages() {
        XCTAssertEqual(SupportedLanguage.allCodes.count, SupportedLanguage.all.count)
    }

    func testFindByCode() {
        let english = SupportedLanguage.find(byCode: "en")
        XCTAssertNotNil(english)
        XCTAssertEqual(english?.name, "English")
        XCTAssertEqual(english?.nativeName, "English")
    }

    func testFindByCodeJapanese() {
        let japanese = SupportedLanguage.find(byCode: "ja")
        XCTAssertNotNil(japanese)
        XCTAssertEqual(japanese?.name, "Japanese")
        XCTAssertEqual(japanese?.nativeName, "日本語")
    }

    func testFindByCodeNotFound() {
        let result = SupportedLanguage.find(byCode: "xx")
        XCTAssertNil(result)
    }

    func testIdentifiable() {
        let lang = SupportedLanguage(code: "en", name: "English", nativeName: "English")
        XCTAssertEqual(lang.id, "en")
    }

    func testContainsOriginal27Languages() {
        let originalCodes = ["en", "es", "fr", "de", "it", "pt", "ru", "ja", "ko", "zh",
                             "nl", "pl", "uk", "hi", "tr", "vi", "th", "id", "sv", "da",
                             "no", "fi", "cs", "ro", "hu", "el", "he"]
        for code in originalCodes {
            XCTAssertTrue(SupportedLanguage.allCodes.contains(code), "Missing language: \(code)")
        }
    }

    func testContainsNewlyAddedLanguages() {
        let newCodes = ["af", "sq", "am", "ar", "hy", "az", "eu", "be", "bn", "bs",
                        "bg", "ca", "hr", "et", "ka", "gu", "is", "kn", "kk", "km",
                        "lv", "lt", "mk", "ms", "ml", "mt", "mn", "ne", "fa", "pa",
                        "sr", "sk", "sl", "sw", "ta", "te", "ur", "uz", "cy", "yo"]
        for code in newCodes {
            XCTAssertTrue(SupportedLanguage.allCodes.contains(code), "Missing new language: \(code)")
        }
    }

    /// 3.0 removed auto-detection. The old sentinel must not have crept back into
    /// the language list, where it would reach the engine as an invalid code.
    func testLegacyAutoCodeIsNotALanguage() {
        XCTAssertFalse(SupportedLanguage.allCodes.contains("auto"))
        XCTAssertNil(SupportedLanguage.find(byCode: "auto"))
    }

    func testLanguagesAreSortedAlphabetically() {
        let names = SupportedLanguage.all.map { $0.name }
        XCTAssertEqual(names, names.sorted(), "Languages should be sorted alphabetically by name")
    }
}
