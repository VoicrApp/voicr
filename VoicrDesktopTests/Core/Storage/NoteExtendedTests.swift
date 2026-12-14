import XCTest
import SwiftData
@testable import Voicr_Desktop

@MainActor
final class NoteExtendedTests: XCTestCase {

    // MARK: - Content Hash

    func testContentHashDeterministic() {
        let hash1 = Note.generateContentHash("Hello world")
        let hash2 = Note.generateContentHash("Hello world")
        XCTAssertEqual(hash1, hash2)
    }

    func testContentHashDifferentContent() {
        let hash1 = Note.generateContentHash("Hello")
        let hash2 = Note.generateContentHash("World")
        XCTAssertNotEqual(hash1, hash2)
    }

    func testContentHashCaseSensitive() {
        let hash1 = Note.generateContentHash("Hello")
        let hash2 = Note.generateContentHash("hello")
        XCTAssertNotEqual(hash1, hash2)
    }

    func testContentHashEmptyString() {
        let hash = Note.generateContentHash("")
        XCTAssertFalse(hash.isEmpty)
    }

    func testContentHashUnicode() {
        let hash = Note.generateContentHash("日本語テスト 🎉")
        XCTAssertFalse(hash.isEmpty)
    }

    // MARK: - Preview

    func testPreviewShortContent() {
        let note = Note(content: "Short")
        XCTAssertEqual(note.preview, "Short")
    }

    func testPreviewLongContent() {
        let content = String(repeating: "x", count: 200)
        let note = Note(content: content)
        XCTAssertTrue(note.preview.count <= 103) // 100 + "..."
    }

    // MARK: - updateContent

    func testUpdateContentChangesHash() {
        let note = Note(content: "Original")
        let originalHash = note.contentHash
        note.updateContent("Updated")
        XCTAssertNotEqual(note.contentHash, originalHash)
        XCTAssertEqual(note.content, "Updated")
    }

    // MARK: - Init with sourceRecordingId

    func testInitWithSourceRecordingId() {
        let id = UUID()
        let note = Note(content: "Test", sourceRecordingId: id)
        XCTAssertEqual(note.sourceRecordingId, id)
    }

    func testInitWithoutSourceRecordingId() {
        let note = Note(content: "Test")
        XCTAssertNil(note.sourceRecordingId)
    }

    // MARK: - Deduplication

    func testDeduplicationByHash() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let note1 = Note(content: "Same content")
        context.insert(note1)
        try context.save()

        // Check hash before inserting duplicate
        let hash = Note.generateContentHash("Same content")
        let predicate = #Predicate<Note> { $0.contentHash == hash }
        let count = try context.fetchCount(FetchDescriptor(predicate: predicate))
        XCTAssertEqual(count, 1, "Should find existing note with same hash")
    }

    func testUniqueIDsForSameContent() {
        let note1 = Note(content: "Same")
        let note2 = Note(content: "Same")
        XCTAssertNotEqual(note1.id, note2.id)
        XCTAssertEqual(note1.contentHash, note2.contentHash)
    }
}
