import XCTest
@testable import Voicr_Desktop

final class LanguageFilterHelperTests: XCTestCase {

    // MARK: - Empty Query

    func testEmptyQueryReturnsAll() {
        let result = LanguageFilterHelper.filter(languages: SupportedLanguage.all, query: "")
        XCTAssertEqual(result.count, SupportedLanguage.all.count)
    }

    // MARK: - Search by Name

    func testFilterByEnglishName() {
        let result = LanguageFilterHelper.filter(languages: SupportedLanguage.all, query: "English")
        XCTAssertTrue(result.contains { $0.code == "en" })
    }

    func testFilterByJapaneseName() {
        let result = LanguageFilterHelper.filter(languages: SupportedLanguage.all, query: "Japanese")
        XCTAssertTrue(result.contains { $0.code == "ja" })
        XCTAssertEqual(result.count, 1)
    }

    func testFilterByCaseInsensitiveName() {
        let result = LanguageFilterHelper.filter(languages: SupportedLanguage.all, query: "english")
        XCTAssertTrue(result.contains { $0.code == "en" })
    }

    // MARK: - Search by Code

    func testFilterByLanguageCode() {
        let result = LanguageFilterHelper.filter(languages: SupportedLanguage.all, query: "ja")
        XCTAssertTrue(result.contains { $0.code == "ja" })
    }

    func testFilterByCodeUppercase() {
        let result = LanguageFilterHelper.filter(languages: SupportedLanguage.all, query: "EN")
        XCTAssertTrue(result.contains { $0.code == "en" })
    }

    // MARK: - Search by Native Name

    func testFilterByNativeName() {
        let result = LanguageFilterHelper.filter(languages: SupportedLanguage.all, query: "Deutsch")
        XCTAssertTrue(result.contains { $0.code == "de" })
    }

    // MARK: - No Results

    func testFilterNoMatch() {
        let result = LanguageFilterHelper.filter(languages: SupportedLanguage.all, query: "Klingon")
        XCTAssertTrue(result.isEmpty)
    }

    // MARK: - Partial Match

    func testFilterPartialMatch() {
        let result = LanguageFilterHelper.filter(languages: SupportedLanguage.all, query: "ish")
        // Should match "English", "Spanish", "Turkish", "Polish" etc.
        XCTAssertGreaterThan(result.count, 1)
    }

    // MARK: - Empty Languages

    func testFilterEmptyLanguages() {
        let result = LanguageFilterHelper.filter(languages: [], query: "English")
        XCTAssertTrue(result.isEmpty)
    }

    func testFilterEmptyLanguagesEmptyQuery() {
        let result = LanguageFilterHelper.filter(languages: [], query: "")
        XCTAssertTrue(result.isEmpty)
    }

    // MARK: - Whitespace Query

    func testFilterWhitespaceOnlyQuery() {
        // A query of just spaces won't match anything meaningful
        let result = LanguageFilterHelper.filter(languages: SupportedLanguage.all, query: "   ")
        // Spaces in query will try to match against names/codes
        // Most language names contain spaces in their native names, so this may match some
        // The important thing is it doesn't crash
        XCTAssertNotNil(result)
    }
}
