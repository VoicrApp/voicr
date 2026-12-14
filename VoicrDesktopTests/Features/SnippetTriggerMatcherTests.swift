import XCTest
@testable import Voicr_Desktop

final class SnippetTriggerMatcherTests: XCTestCase {

    private func makeSnippet(_ trigger: String, enabled: Bool = true) -> Snippet {
        Snippet(trigger: trigger, expansion: "EXPANSION_FOR_\(trigger)", isEnabled: enabled)
    }

    // MARK: - Basic match cases

    func testTriggerAtStartOfBuffer() {
        let snippet = makeSnippet("addr")
        XCTAssertEqual(
            SnippetTriggerMatcher.match(buffer: "addr", snippets: [snippet])?.trigger,
            "addr"
        )
    }

    func testTriggerAfterSpace() {
        let snippet = makeSnippet("addr")
        XCTAssertEqual(
            SnippetTriggerMatcher.match(buffer: "hello addr", snippets: [snippet])?.trigger,
            "addr"
        )
    }

    func testTriggerAfterPunctuation() {
        let snippet = makeSnippet("addr")
        XCTAssertEqual(
            SnippetTriggerMatcher.match(buffer: "say,addr", snippets: [snippet])?.trigger,
            "addr"
        )
    }

    // MARK: - Buffer does not end with trigger

    func testNoMatchWhenBufferDoesNotEndWithTrigger() {
        let snippet = makeSnippet("addr")
        XCTAssertNil(SnippetTriggerMatcher.match(buffer: "address", snippets: [snippet]))
    }

    func testNoMatchOnEmptyBuffer() {
        let snippet = makeSnippet("addr")
        XCTAssertNil(SnippetTriggerMatcher.match(buffer: "", snippets: [snippet]))
    }

    // MARK: - Trigger inside a word (no preceding boundary)

    func testNoMatchWhenTriggerAttachedToPrecedingWord() {
        // Buffer "myaddr" — trigger `addr` appears at the suffix but has no
        // word boundary before it (preceding char is `y`).
        let snippet = makeSnippet("addr")
        XCTAssertNil(SnippetTriggerMatcher.match(buffer: "myaddr", snippets: [snippet]))
    }

    // MARK: - Case sensitivity

    func testCaseSensitiveNoMatch() {
        let snippet = makeSnippet("addr")
        XCTAssertNil(SnippetTriggerMatcher.match(buffer: "ADDR", snippets: [snippet]))
    }

    func testCaseSensitiveMixedNoMatch() {
        let snippet = makeSnippet("addr")
        XCTAssertNil(SnippetTriggerMatcher.match(buffer: "Addr", snippets: [snippet]))
    }

    // MARK: - Disabled snippets

    func testDisabledSnippetIgnored() {
        let snippet = makeSnippet("addr", enabled: false)
        XCTAssertNil(SnippetTriggerMatcher.match(buffer: "addr", snippets: [snippet]))
    }

    func testEnabledChosenOverDisabledWithSameTrigger() {
        let disabled = makeSnippet("addr", enabled: false)
        let enabled = makeSnippet("addr", enabled: true)
        let result = SnippetTriggerMatcher.match(buffer: "addr", snippets: [disabled, enabled])
        XCTAssertNotNil(result)
        XCTAssertTrue(result?.isEnabled == true)
    }

    // MARK: - Longest-match wins

    func testLongestTriggerWins() {
        let short = makeSnippet("sig")
        let long = makeSnippet("bigsig")
        let result = SnippetTriggerMatcher.match(buffer: "bigsig", snippets: [short, long])
        XCTAssertEqual(result?.trigger, "bigsig")
    }

    func testLongestTriggerWinsWithBoundary() {
        let short = makeSnippet("addr")
        let long = makeSnippet("myaddr")
        // Buffer "say myaddr" — both `addr` and `myaddr` end the buffer.
        // `myaddr` is preceded by a space (boundary) — matches.
        // `addr` is preceded by `y` (not boundary) — rejected.
        let result = SnippetTriggerMatcher.match(buffer: "say myaddr", snippets: [short, long])
        XCTAssertEqual(result?.trigger, "myaddr")
    }

    // MARK: - Multiple snippets, no collision

    func testMultipleSnippetsOnlyMatchingOneSelected() {
        let addr = makeSnippet("addr")
        let sig = makeSnippet("sig")
        let phone = makeSnippet("phone")
        XCTAssertEqual(
            SnippetTriggerMatcher.match(buffer: "hello sig", snippets: [addr, sig, phone])?.trigger,
            "sig"
        )
    }

    // MARK: - Empty trigger guard

    func testEmptyTriggerIgnored() {
        // Snippet with empty trigger is malformed but should never match.
        let snippet = makeSnippet("")
        XCTAssertNil(SnippetTriggerMatcher.match(buffer: "hello", snippets: [snippet]))
    }

    // MARK: - Multiline buffer (boundary char is newline)

    func testTriggerAfterNewline() {
        let snippet = makeSnippet("sig")
        XCTAssertEqual(
            SnippetTriggerMatcher.match(buffer: "line1\nsig", snippets: [snippet])?.trigger,
            "sig"
        )
    }
}

final class SnippetExpansionPlanTests: XCTestCase {
    func testSpaceBoundaryIsRetained() {
        XCTAssertEqual(
            SnippetExpansionPlan.replacementText(expansion: "thank you", boundary: " "),
            "thank you "
        )
    }

    func testPunctuationBoundaryIsRetainedWithSeparatorSpace() {
        for boundary in [".", ",", ";", ":", "!", "?", "(", ")", "[", "]", "{", "}", "\"", "'"] as [Character] {
            XCTAssertEqual(
                SnippetExpansionPlan.replacementText(expansion: "thank you", boundary: boundary),
                "thank you\(boundary) "
            )
        }
    }

    func testTabBoundaryIsRetained() {
        XCTAssertEqual(
            SnippetExpansionPlan.replacementText(expansion: "thank you", boundary: "\t"),
            "thank you\t"
        )
    }

    func testReturnRepresentationsAreNormalizedToNewline() {
        XCTAssertEqual(
            SnippetExpansionPlan.replacementText(expansion: "thank you", boundary: "\n"),
            "thank you\n"
        )
        XCTAssertEqual(
            SnippetExpansionPlan.replacementText(expansion: "thank you", boundary: "\r"),
            "thank you\n"
        )
    }
}

@MainActor
final class ClipboardTransactionTests: XCTestCase {
    func testSnapshotRestoresMixedItemsAndTypesInOrder() {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("voicr-tests-\(UUID())"))
        defer { pasteboard.clearContents() }

        let textAndRTF = NSPasteboardItem()
        textAndRTF.setString("clipboard text", forType: .string)
        textAndRTF.setData(Data("{\\rtf1 clipboard text}".utf8), forType: .rtf)

        let image = NSPasteboardItem()
        image.setData(Data([0x89, 0x50, 0x4E, 0x47]), forType: .png)

        let file = NSPasteboardItem()
        file.setData(Data("file:///tmp/example.txt".utf8), forType: .fileURL)

        XCTAssertTrue(pasteboard.writeObjects([textAndRTF, image, file]))
        let expected = ClipboardSnapshot(pasteboard: pasteboard)

        pasteboard.clearContents()
        pasteboard.setString("temporary snippet", forType: .string)
        XCTAssertTrue(expected.restore(to: pasteboard))

        XCTAssertEqual(ClipboardSnapshot(pasteboard: pasteboard), expected)
    }

    func testPromisedTextSignalsWhenPasteboardRequestsIt() {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("voicr-tests-\(UUID())"))
        defer { pasteboard.clearContents() }

        let provider = ClipboardTextProvider(text: "atomic snippet, ")
        let item = NSPasteboardItem()
        item.setDataProvider(provider, forTypes: [.string])
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([item]))
        XCTAssertFalse(provider.wasRequested)

        XCTAssertEqual(pasteboard.string(forType: .string), "atomic snippet, ")
        XCTAssertTrue(provider.wasRequested)
    }
}
