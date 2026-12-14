import XCTest
import SwiftData
@testable import Voicr_Desktop

final class RecordingTests: XCTestCase {

    // MARK: - Initialization

    func testInitWithDefaults() {
        let recording = Recording(content: "Hello world", language: "en")

        XCTAssertFalse(recording.id.uuidString.isEmpty)
        XCTAssertEqual(recording.content, "Hello world")
        XCTAssertEqual(recording.language, "en")
        XCTAssertNil(recording.appliedRuleId)
        XCTAssertNil(recording.contextApp)
    }

    func testInitWithAllParameters() {
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1000)
        let ruleId = UUID()

        let recording = Recording(
            id: id,
            content: "Test content",
            createdAt: date,
            language: "fr",
            appliedRuleId: ruleId,
            contextApp: "com.apple.mail"
        )

        XCTAssertEqual(recording.id, id)
        XCTAssertEqual(recording.content, "Test content")
        XCTAssertEqual(recording.createdAt, date)
        XCTAssertEqual(recording.language, "fr")
        XCTAssertEqual(recording.appliedRuleId, ruleId)
        XCTAssertEqual(recording.contextApp, "com.apple.mail")
    }

    // MARK: - Preview

    func testPreviewShortContent() {
        let recording = Recording(content: "Short text", language: "en")
        XCTAssertEqual(recording.preview, "Short text")
    }

    func testPreviewExactly100Characters() {
        let content = String(repeating: "a", count: 100)
        let recording = Recording(content: content, language: "en")
        XCTAssertEqual(recording.preview, content)
        XCTAssertFalse(recording.preview.hasSuffix("..."))
    }

    func testPreviewLongContentTruncated() {
        let content = String(repeating: "a", count: 150)
        let recording = Recording(content: content, language: "en")

        XCTAssertEqual(recording.preview.count, 103) // 100 + "..."
        XCTAssertTrue(recording.preview.hasSuffix("..."))
    }

    func testPreviewEmptyContent() {
        let recording = Recording(content: "", language: "en")
        XCTAssertEqual(recording.preview, "")
    }

    // MARK: - SwiftData Persistence

    func testPersistence() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        let recording = Recording(content: "Persisted text", language: "de")
        context.insert(recording)
        try context.save()

        let descriptor = FetchDescriptor<Recording>()
        let fetched = try context.fetch(descriptor)

        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.content, "Persisted text")
        XCTAssertEqual(fetched.first?.language, "de")
    }

    func testMultipleRecordingsPersistence() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        for i in 0..<5 {
            let recording = Recording(content: "Recording \(i)", language: "en")
            context.insert(recording)
        }
        try context.save()

        let descriptor = FetchDescriptor<Recording>()
        let fetched = try context.fetch(descriptor)
        XCTAssertEqual(fetched.count, 5)
    }
}
