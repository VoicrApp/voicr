import XCTest
import SwiftData
@testable import Voicr_Desktop

final class NoteTests: XCTestCase {

    // MARK: - Initialization

    func testInitWithDefaults() {
        let note = Note(content: "My note")

        XCTAssertFalse(note.id.uuidString.isEmpty)
        XCTAssertEqual(note.content, "My note")
        XCTAssertNil(note.sourceRecordingId)
        XCTAssertFalse(note.contentHash.isEmpty)
    }

    func testInitWithSourceRecording() {
        let recordingId = UUID()
        let note = Note(content: "Linked note", sourceRecordingId: recordingId)

        XCTAssertEqual(note.sourceRecordingId, recordingId)
    }

    // MARK: - Content Hash

    func testContentHashDeterministic() {
        let hash1 = Note.generateContentHash("Hello world")
        let hash2 = Note.generateContentHash("Hello world")
        XCTAssertEqual(hash1, hash2)
    }

    func testContentHashDifferentForDifferentContent() {
        let hash1 = Note.generateContentHash("Hello")
        let hash2 = Note.generateContentHash("World")
        XCTAssertNotEqual(hash1, hash2)
    }

    func testContentHashFormat() {
        let hash = Note.generateContentHash("test")
        // MD5 produces 32 hex characters
        XCTAssertEqual(hash.count, 32)
        XCTAssertTrue(hash.allSatisfy { $0.isHexDigit })
    }

    func testContentHashSetOnInit() {
        let note = Note(content: "Test content")
        let expectedHash = Note.generateContentHash("Test content")
        XCTAssertEqual(note.contentHash, expectedHash)
    }

    func testContentHashEmptyString() {
        let hash = Note.generateContentHash("")
        XCTAssertEqual(hash.count, 32)
    }

    // MARK: - Update Content

    func testUpdateContent() {
        let note = Note(content: "Original")
        let originalHash = note.contentHash

        note.updateContent("Updated")

        XCTAssertEqual(note.content, "Updated")
        XCTAssertNotEqual(note.contentHash, originalHash)
        XCTAssertEqual(note.contentHash, Note.generateContentHash("Updated"))
    }

    // MARK: - Preview

    func testPreviewShortContent() {
        let note = Note(content: "Short")
        XCTAssertEqual(note.preview, "Short")
    }

    func testPreviewLongContent() {
        let content = String(repeating: "x", count: 200)
        let note = Note(content: content)

        XCTAssertEqual(note.preview.count, 103)
        XCTAssertTrue(note.preview.hasSuffix("..."))
    }

    // MARK: - SwiftData Persistence

    func testPersistence() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        let note = Note(content: "Persisted note")
        context.insert(note)
        try context.save()

        let descriptor = FetchDescriptor<Note>()
        let fetched = try context.fetch(descriptor)

        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.content, "Persisted note")
        XCTAssertEqual(fetched.first?.contentHash, Note.generateContentHash("Persisted note"))
    }

    func testDeduplicationByHash() throws {
        let container = try makeTestModelContainer()
        let context = ModelContext(container)

        let note1 = Note(content: "Same content")
        context.insert(note1)
        try context.save()

        // Check if duplicate exists before inserting
        let hash = Note.generateContentHash("Same content")
        let predicate = #Predicate<Note> { $0.contentHash == hash }
        let count = try context.fetchCount(FetchDescriptor(predicate: predicate))

        XCTAssertEqual(count, 1, "Should find existing note with same hash")
    }
}
