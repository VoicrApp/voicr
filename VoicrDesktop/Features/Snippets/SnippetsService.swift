import AppKit
import Carbon.HIToolbox
import SwiftData

/// Builds the exact text that replaces a trigger and its typed boundary.
/// Keeping both in one paste avoids a race where a second synthesized event is
/// lost after the asynchronous clipboard operation completes.
enum SnippetExpansionPlan {
    static func replacementText(expansion: String, boundary: Character) -> String {
        expansion + retainedSuffix(for: boundary)
    }

    static func retainedSuffix(for boundary: Character) -> String {
        switch boundary {
        case " ":
            return " "
        case "\t":
            return "\t"
        case "\n", "\r":
            // Cocoa text storage uses LF. Hardware Return is commonly reported
            // as CR by CGEvent, so normalize both representations here.
            return "\n"
        default:
            // Punctuation remains exactly where the user typed it and receives
            // the separator space required by the snippet specification.
            return String(boundary) + " "
        }
    }
}

/// Maintains a small in-memory rolling buffer of recently typed characters and
/// expands a saved snippet when the user finishes typing its trigger (word-
/// boundary semantics). Reads snippets and the master toggle from SwiftData.
/// Suppresses itself during a dictation recording to avoid fighting the
/// recording paste over the clipboard.
@MainActor
final class SnippetsService {
    static let shared = SnippetsService()

    /// Max characters retained for trigger matching. Sized to fit the longest
    /// permitted trigger (`SnippetValidation.maxTriggerLength` = 30) plus
    /// preceding-boundary slack.
    private let maxBufferLength = 64

    private var buffer: String = ""
    private var modelContainer: ModelContainer?
    private weak var appState: AppState?
    private var appActivationObserver: NSObjectProtocol?

    /// Whether an expansion is currently in flight — used to ignore the keystrokes
    /// we generate ourselves while pasting.
    private var isExpanding = false

    private init() {
        appActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // Hop back to the main actor because the closure can fire on an
            // arbitrary queue under sandboxing.
            Task { @MainActor [weak self] in
                self?.resetBuffer()
            }
        }
    }

    deinit {
        if let observer = appActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    func configure(modelContainer: ModelContainer, appState: AppState) {
        self.modelContainer = modelContainer
        self.appState = appState
    }

    // MARK: - Input from HotKeyManager

    func handleCharacters(_ string: String) {
        guard !isExpanding else { return }
        guard isEngineActive() else {
            // Engine off — keep buffer empty so we don't surprise the user
            // when they re-enable snippets mid-sentence.
            if !buffer.isEmpty { buffer = "" }
            return
        }

        for char in string {
            if SnippetValidation.boundaryCharacters.contains(char) {
                handleBoundary(char)
            } else {
                appendToBuffer(String(char))
            }
        }
    }

    func resetBuffer() {
        buffer = ""
    }

    // MARK: - Internal

    private func handleBoundary(_ boundary: Character) {
        let snippets = fetchSnippets()
        if let match = SnippetTriggerMatcher.match(buffer: buffer, snippets: snippets) {
            executeExpansion(snippet: match, boundary: boundary)
        } else {
            appendToBuffer(String(boundary))
        }
    }

    private func appendToBuffer(_ text: String) {
        buffer += text
        if buffer.count > maxBufferLength {
            buffer = String(buffer.suffix(maxBufferLength))
        }
    }

    private func executeExpansion(snippet: Snippet, boundary: Character) {
        let triggerLength = snippet.trigger.count
        let trigger = snippet.trigger
        let expansionTemplate = snippet.expansion
        Log.snippets.info("Expanding snippet trigger=\"\(trigger, privacy: .private)\"")

        // Snapshot clipboard contents BEFORE we paste, so `{clipboard}`
        // resolves to what the user had on the pasteboard at expansion time.
        let clipboardSnapshot = NSPasteboard.general.string(forType: .string)

        let resolved = PlaceholderResolver.resolve(
            text: expansionTemplate,
            now: Date(),
            clipboardString: clipboardSnapshot
        )
        let replacement = SnippetExpansionPlan.replacementText(
            expansion: resolved,
            boundary: boundary
        )

        isExpanding = true
        buffer = ""

        // Delete the trigger + boundary the user already typed.
        sendBackspaces(count: triggerLength + 1)

        Task { @MainActor [weak self] in
            // Paste the expansion and retained boundary as one operation. The
            // previous two-phase paste + synthetic-key sequence could lose the
            // second event in the destination application.
            await ClipboardService.shared.insert(replacement, appendTrailingSpace: false)
            // Keep the gate open briefly so generated Cmd+V callbacks do not
            // pollute the rolling buffer.
            try? await Task.sleep(for: .milliseconds(100))
            self?.isExpanding = false
        }
    }

    private func sendBackspaces(count: Int) {
        guard count > 0 else { return }
        let source = CGEventSource(stateID: .hidSystemState)
        for _ in 0..<count {
            let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: true)
            let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: false)
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
        }
    }

    // MARK: - State queries

    private func isEngineActive() -> Bool {
        guard let container = modelContainer else { return false }
        let context = container.mainContext
        let settings = AppSettings.resolve(in: context)
        guard settings.snippetsEnabled else { return false }
        if appState?.recordingStatus == .recording { return false }
        return true
    }

    private func fetchSnippets() -> [Snippet] {
        guard let container = modelContainer else { return [] }
        let context = container.mainContext
        let predicate = #Predicate<Snippet> { $0.isEnabled }
        let descriptor = FetchDescriptor<Snippet>(predicate: predicate)
        do {
            return try context.fetch(descriptor)
        } catch {
            Log.snippets.error("fetchSnippets failed: \(error)")
            return []
        }
    }
}
