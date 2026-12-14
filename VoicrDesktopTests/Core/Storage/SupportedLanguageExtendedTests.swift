import XCTest
@testable import Voicr_Desktop

final class SupportedLanguageExtendedTests: XCTestCase {

    // MARK: - All languages have valid data

    func testAllLanguagesHaveNonEmptyCode() {
        for lang in SupportedLanguage.all {
            XCTAssertFalse(lang.code.isEmpty, "\(lang.name) has empty code")
        }
    }

    func testAllLanguagesHaveNonEmptyName() {
        for lang in SupportedLanguage.all {
            XCTAssertFalse(lang.name.isEmpty, "Language with code \(lang.code) has empty name")
        }
    }

    func testAllLanguagesHaveNonEmptyNativeName() {
        for lang in SupportedLanguage.all {
            XCTAssertFalse(lang.nativeName.isEmpty, "\(lang.name) has empty native name")
        }
    }

    func testAllLanguagesHaveShortCode() {
        for lang in SupportedLanguage.all {
            XCTAssertTrue(lang.code.count >= 2 && lang.code.count <= 3, "\(lang.name) code '\(lang.code)' has unexpected length")
        }
    }

    // MARK: - Uniqueness

    func testAllCodesAreUnique() {
        let codes = SupportedLanguage.all.map(\.code)
        XCTAssertEqual(Set(codes).count, codes.count, "Duplicate language codes found")
    }

    func testAllNamesAreUnique() {
        let names = SupportedLanguage.all.map(\.name)
        XCTAssertEqual(Set(names).count, names.count, "Duplicate language names found")
    }

    // MARK: - allCodes matches all

    func testAllCodesMatchesCount() {
        XCTAssertEqual(SupportedLanguage.allCodes.count, SupportedLanguage.all.count)
    }

    func testAllCodesContainsEveryLanguage() {
        for lang in SupportedLanguage.all {
            XCTAssertTrue(SupportedLanguage.allCodes.contains(lang.code))
        }
    }

    // MARK: - find(byCode:) for specific languages

    func testFindEnglish() {
        let lang = SupportedLanguage.find(byCode: "en")
        XCTAssertNotNil(lang)
        XCTAssertEqual(lang?.name, "English")
        XCTAssertEqual(lang?.nativeName, "English")
    }

    func testFindJapanese() {
        let lang = SupportedLanguage.find(byCode: "ja")
        XCTAssertNotNil(lang)
        XCTAssertEqual(lang?.name, "Japanese")
        XCTAssertEqual(lang?.nativeName, "日本語")
    }

    func testFindChinese() {
        let lang = SupportedLanguage.find(byCode: "zh")
        XCTAssertNotNil(lang)
        XCTAssertEqual(lang?.name, "Chinese")
    }

    func testFindInvalidCode() {
        XCTAssertNil(SupportedLanguage.find(byCode: "xx"))
        XCTAssertNil(SupportedLanguage.find(byCode: ""))
        XCTAssertNil(SupportedLanguage.find(byCode: "eng"))
    }

    // MARK: - Identifiable

    func testIdEqualsCode() {
        for lang in SupportedLanguage.all {
            XCTAssertEqual(lang.id, lang.code)
        }
    }

    // MARK: - Known language count

    func testExactLanguageCount() {
        XCTAssertEqual(SupportedLanguage.all.count, 100)
    }

    // MARK: - Specific languages exist

    func testContainsCommonLanguages() {
        let commonCodes = ["en", "fr", "de", "es", "it", "ja", "ko", "zh", "ru", "pt"]
        for code in commonCodes {
            XCTAssertTrue(SupportedLanguage.allCodes.contains(code), "Missing common language: \(code)")
        }
    }

    func testContainsAllListedLanguages() {
        let expectedCodes = [
            "zh", "cs", "da", "nl", "en", "fi", "fr", "de", "el", "he",
            "hi", "hu", "id", "it", "ja", "ko", "no", "pl", "pt", "ro",
            "ru", "es", "sv", "th", "tr", "uk", "vi"
        ]
        for code in expectedCodes {
            XCTAssertNotNil(SupportedLanguage.find(byCode: code), "Missing language code: \(code)")
        }
    }
}
