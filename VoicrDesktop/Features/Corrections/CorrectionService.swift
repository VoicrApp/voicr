import AppKit
import SwiftData

/// Orchestrates the correction flow:
/// 1. Read selected text from the active app
/// 2. Show the correction picker panel
/// 3. Send to API with the chosen correction prompt
/// 4. Replace the selected text with the corrected version
@MainActor
class CorrectionService {
    static let shared = CorrectionService()

    private var currentTask: Task<Void, Never>?
    private var modelContainer: ModelContainer?

    private init() {}

    deinit {
        currentTask?.cancel()
    }

    func configure(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    func triggerCorrection() {
        // Toggle: dismiss if panel is already open
        if CorrectionPanel.shared.isVisible {
            cancelAndDismiss()
            return
        }

        // Cancel any in-flight task before starting a new one
        currentTask?.cancel()
        currentTask = nil

        // Check accessibility permission
        guard AXIsProcessTrusted() else {
            Log.correction.warning("CorrectionService: no accessibility permission")
            HotKeyManager.requestAccessibilityPermission()
            return
        }

        // Corrections are pure AI work: without an engine there is nothing to
        // apply, so say so instead of reading the selection and failing later.
        guard AIEngine.shared.isConfigured else {
            Log.correction.info("CorrectionService: no AI engine configured, showing setup hint")
            let panel = CorrectionPanel.shared
            panel.onDismiss = { [weak self] in
                self?.currentTask = nil
            }
            panel.showNeedsAISetup()
            return
        }

        // Fetch enabled corrections
        let corrections = fetchEnabledCorrections()
        if corrections.isEmpty {
            Log.correction.info("CorrectionService: no corrections configured, showing hint")
            let panel = CorrectionPanel.shared
            panel.onDismiss = { [weak self] in
                self?.currentTask = nil
            }
            panel.showEmpty()
            return
        }

        // Read selected text
        currentTask = Task {
            guard let selectedText = await TextReader.readSelectedText(), !selectedText.isEmpty else {
                Log.correction.debug("CorrectionService: no text selected")
                currentTask = nil
                return
            }

            Log.correction.debug("CorrectionService: read \(selectedText.count) chars")

            // Show picker
            let panel = CorrectionPanel.shared

            panel.onDismiss = { [weak self] in
                self?.cancelAndDismiss()
            }

            panel.onCorrectionSelected = { [weak self] correction in
                self?.applyCorrection(correction: correction, text: selectedText)
            }

            panel.show(corrections: corrections)
        }
    }

    private func cancelAndDismiss() {
        currentTask?.cancel()
        currentTask = nil
        CorrectionPanel.shared.dismiss()
    }

    private func applyCorrection(correction: Correction, text: String) {
        currentTask?.cancel()
        currentTask = Task {
            let panel = CorrectionPanel.shared

            // Show loading
            panel.showLoading()

            do {
                let corrected = try await AIEngine.shared.correct(
                    text: text,
                    instruction: correction.prompt
                )
                let trimmed = corrected.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    Log.correction.warning("CorrectionService: engine returned empty text, leaving the selection alone")
                    panel.dismiss()
                    SoundService.shared.playError()
                    currentTask = nil
                    return
                }
                Log.correction.info("CorrectionService: got corrected text (\(trimmed.count) chars)")

                // Dismiss panel
                panel.dismiss()

                // Small delay to let panel close and focus return
                try? await Task.sleep(for: .milliseconds(100))

                // Replace selected text
                await ClipboardService.shared.insert(trimmed)
                Log.correction.debug("CorrectionService: replaced text")

                SoundService.shared.playComplete()
            } catch {
                Log.correction.error("CorrectionService: error - \(error)")
                panel.dismiss()
                SoundService.shared.playError()
            }

            currentTask = nil
        }
    }

    private func fetchEnabledCorrections() -> [Correction] {
        guard let container = modelContainer else { return [] }
        let context = container.mainContext
        let predicate = #Predicate<Correction> { $0.isEnabled }
        let descriptor = FetchDescriptor<Correction>(predicate: predicate, sortBy: [SortDescriptor(\.name)])
        do {
            return try context.fetch(descriptor)
        } catch {
            Log.correction.error("fetchEnabledCorrections: failed - \(error)")
            return []
        }
    }
}
