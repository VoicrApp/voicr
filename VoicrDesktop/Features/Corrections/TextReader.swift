import AppKit
import Carbon.HIToolbox

/// Reads selected text from the active text field using AX API first, falling back to Cmd+C copy
enum TextReader {

    /// Main entry point: try AX read first, fall back to Cmd+C copy
    @MainActor
    static func readSelectedText() async -> String? {
        // Strategy 1: Direct AX read (no clipboard touch)
        if let text = readViaAccessibility(), !text.isEmpty {
            Log.text.debug("TextReader: read via AX API")
            return text
        }

        Log.text.debug("TextReader: AX failed, falling back to Cmd+C copy")
        return await readViaCopy()
    }

    /// Read selected text directly via Accessibility API
    private static func readViaAccessibility() -> String? {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            Log.text.debug("TextReader AX: no frontmost app")
            return nil
        }

        Log.text.debug("TextReader AX: frontmost app = \(app.localizedName ?? "?") pid=\(app.processIdentifier)")

        let appElement = AXUIElementCreateApplication(app.processIdentifier)

        var focusedElement: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedElement
        )

        guard result == .success, let element = focusedElement as! AXUIElement? else {
            Log.text.debug("TextReader AX: no focused element (error \(result.rawValue))")
            return nil
        }

        var selectedText: CFTypeRef?
        let textResult = AXUIElementCopyAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            &selectedText
        )

        guard textResult == .success, let text = selectedText as? String else {
            Log.text.debug("TextReader AX: kAXSelectedTextAttribute failed (error \(textResult.rawValue))")
            return nil
        }

        return text
    }

    /// Read selected text via Cmd+C with full clipboard preservation
    @MainActor
    private static func readViaCopy() async -> String? {
        let pasteboard = NSPasteboard.general

        // Save current clipboard contents
        let previousContents = pasteboard.pasteboardItems?.compactMap { item -> [NSPasteboard.PasteboardType: Data]? in
            var itemData: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    itemData[type] = data
                }
            }
            return itemData.isEmpty ? nil : itemData
        }

        // Clear and simulate Cmd+C
        pasteboard.clearContents()

        simulateCopy()

        // Wait for copy to complete
        try? await Task.sleep(for: .milliseconds(200))

        // Read the copied text
        let copiedText = pasteboard.string(forType: .string)

        // Restore previous clipboard contents
        pasteboard.clearContents()
        if let previousContents, !previousContents.isEmpty {
            for itemData in previousContents {
                let item = NSPasteboardItem()
                for (type, data) in itemData {
                    item.setData(data, forType: type)
                }
                pasteboard.writeObjects([item])
            }
        }

        return copiedText
    }

    /// Simulate Cmd+C keystroke via HID event tap
    private static func simulateCopy() {
        let source = CGEventSource(stateID: .hidSystemState)

        let cDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: true)
        cDown?.flags = .maskCommand

        let cUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: false)
        cUp?.flags = .maskCommand

        let location = CGEventTapLocation.cghidEventTap
        cDown?.post(tap: location)
        cUp?.post(tap: location)
    }
}
