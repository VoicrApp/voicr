import XCTest
import SwiftData
@testable import Voicr_Desktop

@MainActor
final class FilterHelpersTests: XCTestCase {

    // MARK: - Filter with empty search

    func testFilterEmptySearchReturnsAll() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let r1 = Recording(content: "Hello world", language: "en", contextApp: nil)
        let r2 = Recording(content: "Goodbye world", language: "en", contextApp: nil)
        context.insert(r1)
        context.insert(r2)
        try context.save()

        let recordings = try context.fetch(FetchDescriptor<Recording>())
        let filtered = FilterHelpers.filter(recordings, searchText: "", contentKeyPath: \.content)
        XCTAssertEqual(filtered.count, 2)
    }

    // MARK: - Filter with matching search

    func testFilterMatchingSearch() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let r1 = Recording(content: "Hello world", language: "en", contextApp: nil)
        let r2 = Recording(content: "Goodbye moon", language: "en", contextApp: nil)
        context.insert(r1)
        context.insert(r2)
        try context.save()

        let recordings = try context.fetch(FetchDescriptor<Recording>())
        let filtered = FilterHelpers.filter(recordings, searchText: "Hello", contentKeyPath: \.content)
        XCTAssertEqual(filtered.count, 1)
        XCTAssertEqual(filtered.first?.content, "Hello world")
    }

    // MARK: - Filter case insensitive

    func testFilterCaseInsensitive() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let r1 = Recording(content: "Hello World", language: "en", contextApp: nil)
        context.insert(r1)
        try context.save()

        let recordings = try context.fetch(FetchDescriptor<Recording>())
        let filtered = FilterHelpers.filter(recordings, searchText: "hello", contentKeyPath: \.content)
        XCTAssertEqual(filtered.count, 1)
    }

    // MARK: - Filter no match

    func testFilterNoMatch() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let r1 = Recording(content: "Hello world", language: "en", contextApp: nil)
        context.insert(r1)
        try context.save()

        let recordings = try context.fetch(FetchDescriptor<Recording>())
        let filtered = FilterHelpers.filter(recordings, searchText: "xyz", contentKeyPath: \.content)
        XCTAssertTrue(filtered.isEmpty)
    }

    // MARK: - Filter empty array

    func testFilterEmptyArray() {
        let filtered = FilterHelpers.filter([Recording](), searchText: "test", contentKeyPath: \.content)
        XCTAssertTrue(filtered.isEmpty)
    }

    // MARK: - Filter with Notes

    func testFilterNotes() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let n1 = Note(content: "Meeting notes for Monday")
        let n2 = Note(content: "Shopping list")
        context.insert(n1)
        context.insert(n2)
        try context.save()

        let notes = try context.fetch(FetchDescriptor<Note>())
        let filtered = FilterHelpers.filter(notes, searchText: "meeting", contentKeyPath: \.content)
        XCTAssertEqual(filtered.count, 1)
        XCTAssertTrue(filtered.first!.content.contains("Meeting"))
    }

    // MARK: - Group

    func testGroupByDate() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let r1 = Recording(content: "Today recording", language: "en", contextApp: nil)
        context.insert(r1)
        try context.save()

        let recordings = try context.fetch(FetchDescriptor<Recording>())
        let grouped = FilterHelpers.group(recordings, dateKeyPath: \.createdAt)
        XCTAssertTrue(grouped[.today]?.count == 1)
    }

    func testGroupMultipleItems() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let r1 = Recording(content: "First", language: "en", contextApp: nil)
        let r2 = Recording(content: "Second", language: "en", contextApp: nil)
        context.insert(r1)
        context.insert(r2)
        try context.save()

        let recordings = try context.fetch(FetchDescriptor<Recording>())
        let grouped = FilterHelpers.group(recordings, dateKeyPath: \.createdAt)
        // Both created now, so both should be in "today"
        XCTAssertEqual(grouped[.today]?.count, 2)
    }

    func testGroupEmptyArray() {
        let grouped = FilterHelpers.group([Recording](), dateKeyPath: \.createdAt)
        XCTAssertTrue(grouped.isEmpty)
    }

    // MARK: - Filter partial match

    func testFilterPartialMatch() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let r1 = Recording(content: "Hello beautiful world", language: "en", contextApp: nil)
        let r2 = Recording(content: "Goodbye cruel world", language: "en", contextApp: nil)
        context.insert(r1)
        context.insert(r2)
        try context.save()

        let recordings = try context.fetch(FetchDescriptor<Recording>())
        let filtered = FilterHelpers.filter(recordings, searchText: "world", contentKeyPath: \.content)
        XCTAssertEqual(filtered.count, 2)
    }

    // MARK: - Group notes

    func testGroupNotesByDate() throws {
        let container = try makeTestModelContainer()
        let context = container.mainContext

        let n1 = Note(content: "Note 1")
        let n2 = Note(content: "Note 2")
        context.insert(n1)
        context.insert(n2)
        try context.save()

        let notes = try context.fetch(FetchDescriptor<Note>())
        let grouped = FilterHelpers.group(notes, dateKeyPath: \.createdAt)
        XCTAssertEqual(grouped[.today]?.count, 2)
    }
}
