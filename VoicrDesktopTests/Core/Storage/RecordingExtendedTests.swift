import XCTest
import SwiftData
@testable import Voicr_Desktop

@MainActor
final class RecordingExtendedTests: XCTestCase {

    // MARK: - Preview Edge Cases

    func testPreviewEmptyContent() {
        let recording = Recording(content: "", language: "en", contextApp: nil)
        XCTAssertEqual(recording.preview, "")
    }

    func testPreviewExactly100Characters() {
        let content = String(repeating: "a", count: 100)
        let recording = Recording(content: content, language: "en", contextApp: nil)
        XCTAssertEqual(recording.preview.count, 100)
        XCTAssertFalse(recording.preview.hasSuffix("..."))
    }

    func testPreview101Characters() {
        let content = String(repeating: "a", count: 101)
        let recording = Recording(content: content, language: "en", contextApp: nil)
        XCTAssertTrue(recording.preview.hasSuffix("..."))
        XCTAssertLessThanOrEqual(recording.preview.count, 103)
    }

    func testPreviewWithNewlines() {
        let recording = Recording(content: "Line 1\nLine 2\nLine 3", language: "en", contextApp: nil)
        XCTAssertTrue(recording.preview.contains("\n"))
    }

    // MARK: - Init Properties

    func testInitSetsLanguage() {
        let recording = Recording(content: "Test", language: "ja", contextApp: nil)
        XCTAssertEqual(recording.language, "ja")
    }

    func testInitSetsContextApp() {
        let recording = Recording(content: "Test", language: "en", contextApp: "com.apple.Safari")
        XCTAssertEqual(recording.contextApp, "com.apple.Safari")
    }

    func testInitNilContextApp() {
        let recording = Recording(content: "Test", language: "en", contextApp: nil)
        XCTAssertNil(recording.contextApp)
    }

    func testInitSetsCreatedAt() {
        let before = Date()
        let recording = Recording(content: "Test", language: "en", contextApp: nil)
        let after = Date()
        XCTAssertGreaterThanOrEqual(recording.createdAt, before)
        XCTAssertLessThanOrEqual(recording.createdAt, after)
    }

    func testInitGeneratesUniqueID() {
        let r1 = Recording(content: "Test", language: "en", contextApp: nil)
        let r2 = Recording(content: "Test", language: "en", contextApp: nil)
        XCTAssertNotEqual(r1.id, r2.id)
    }

    // MARK: - SwiftData Persistence

    func testMultipleRecordingsPersist() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        for i in 0..<10 {
            let recording = Recording(content: "Recording \(i)", language: "en", contextApp: nil)
            context.insert(recording)
        }
        try context.save()

        let recordings = try context.fetch(FetchDescriptor<Recording>())
        XCTAssertEqual(recordings.count, 10)
    }

    func testRecordingDeleteFromSwiftData() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let recording = Recording(content: "To delete", language: "en", contextApp: nil)
        context.insert(recording)
        try context.save()

        context.delete(recording)
        try context.save()

        let recordings = try context.fetch(FetchDescriptor<Recording>())
        XCTAssertEqual(recordings.count, 0)
    }
}
