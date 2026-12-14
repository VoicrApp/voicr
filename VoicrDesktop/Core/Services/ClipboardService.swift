import AppKit
import Carbon.HIToolbox

/// An ordered, byte-for-byte snapshot of every pasteboard item and type.
struct ClipboardSnapshot: Equatable {
    struct Item: Equatable {
        struct Representation: Equatable {
            let type: NSPasteboard.PasteboardType
            let data: Data
        }

        let representations: [Representation]
    }

    let items: [Item]

    init(pasteboard: NSPasteboard) {
        items = pasteboard.pasteboardItems?.map { item in
            Item(
                representations: item.types.compactMap { type in
                    item.data(forType: type).map {
                        Item.Representation(type: type, data: $0)
                    }
                }
            )
        } ?? []
    }

    @discardableResult
    func restore(to pasteboard: NSPasteboard) -> Bool {
        pasteboard.clearContents()
        guard !items.isEmpty else { return true }

        let restoredItems = items.map { snapshot in
            let item = NSPasteboardItem()
            for representation in snapshot.representations {
                item.setData(representation.data, forType: representation.type)
            }
            return item
        }
        return pasteboard.writeObjects(restoredItems)
    }
}

/// Provides temporary paste text lazily and records when a destination actually
/// requests it. The signal lets ClipboardService avoid restoring a complex prior
/// clipboard before a slow destination has consumed the snippet.
final class ClipboardTextProvider: NSObject, NSPasteboardItemDataProvider, @unchecked Sendable {
    private let text: String
    private let lock = NSLock()
    private var requested = false

    init(text: String) {
        self.text = text
    }

    var wasRequested: Bool {
        lock.lock()
        defer { lock.unlock() }
        return requested
    }

    func pasteboard(
        _ pasteboard: NSPasteboard?,
        item: NSPasteboardItem,
        provideDataForType type: NSPasteboard.PasteboardType
    ) {
        guard type == .string else { return }
        item.setString(text, forType: .string)
        lock.lock()
        requested = true
        lock.unlock()
    }

    func waitUntilRequested(timeout: Duration) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while clock.now < deadline {
            if wasRequested { return true }
            do {
                try await Task.sleep(for: .milliseconds(10))
            } catch {
                return wasRequested
            }
        }
        return wasRequested
    }
}

/// Main-actor clipboard service for inserting text into any app via Cmd+V paste.
/// AppKit pasteboard access and synthetic input both belong on the main thread;
/// main-actor isolation also serializes overlapping insertion transactions.
@MainActor
final class ClipboardService {

    static let shared = ClipboardService()

    /// Paste text into the frontmost app's focused field with clipboard preservation.
    /// When `appendTrailingSpace` is true (the dictation use case), a trailing
    /// space is added so consecutive insertions don't merge words. Snippet
    /// expansion passes `false` because its atomic replacement text already
    /// contains the user's boundary and any required separator.
    func insert(_ text: String, appendTrailingSpace: Bool = true) async {
        let pasteboard = NSPasteboard.general
        let snapshot = ClipboardSnapshot(pasteboard: pasteboard)
        defer {
            if !snapshot.restore(to: pasteboard) {
                Log.text.error("ClipboardService: failed to restore previous pasteboard items")
            }
        }

        let textToInsert: String
        if appendTrailingSpace {
            textToInsert = text.hasSuffix(" ") ? text : text + " "
        } else {
            textToInsert = text
        }

        // Promise the text rather than placing eager data on the pasteboard. The
        // provider's request signal is our acknowledgment that the destination
        // has consumed the temporary value and it is safe to restore mixed data.
        let provider = ClipboardTextProvider(text: textToInsert)
        let temporaryItem = NSPasteboardItem()
        temporaryItem.setDataProvider(provider, forTypes: [.string])
        pasteboard.clearContents()
        guard pasteboard.writeObjects([temporaryItem]) else {
            Log.text.error("ClipboardService: failed to write temporary paste text")
            return
        }

        // Simulate Cmd+V via HID event tap (works universally, including WebKit views)
        simulatePaste()

        // Plain targets request the text immediately; complex/rich clipboard
        // states can delay dispatch. Wait for the actual read instead of racing a
        // fixed 200 ms timer. The timeout prevents a failed paste from owning the
        // user's clipboard indefinitely.
        let consumed = await provider.waitUntilRequested(timeout: .seconds(2))
        if consumed {
            // Let the destination finish applying bytes it just requested before
            // the deferred restore changes the system pasteboard again.
            try? await Task.sleep(for: .milliseconds(50))
        } else {
            Log.text.warning("ClipboardService: destination did not request paste text before timeout")
        }

        Log.text.debug("ClipboardService: inserted via acknowledged Cmd+V paste")
    }

    /// Copy text to clipboard (no paste, no preservation)
    func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    // MARK: - Private

    private func simulatePaste() {
        let source = CGEventSource(stateID: .hidSystemState)

        let vDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true)
        vDown?.flags = .maskCommand

        let vUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        vUp?.flags = .maskCommand

        let tap = CGEventTapLocation.cghidEventTap
        vDown?.post(tap: tap)
        vUp?.post(tap: tap)
    }
}
