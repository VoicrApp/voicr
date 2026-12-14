import SwiftUI
import SwiftData
import Carbon.HIToolbox
import Combine

extension Notification.Name {
    static let openMainWindow = Notification.Name("openMainWindow")
}

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    private var permissionCheckTimer: Timer?
    private var lastAccessibilityGrantedState: Bool?
    private var engineSettingsCancellables = Set<AnyCancellable>()
    private var terminationCleanupInProgress = false
    private(set) var statusItemController: StatusItemController?

    // Reference to AppState for hotkey callbacks
    var appState: AppState?
    var modelContainer: ModelContainer?

    /// The `WindowGroup`'s window, captured by `WindowAccessor`.
    ///
    /// Retained deliberately: Voicr stays alive in the menu bar after its only
    /// window closes. If this were weak, SwiftUI/AppKit could release the window and
    /// both the tray's Open action and Command-O would have nothing to show.
    /// Looking it up by title is not reliable because `navigationTitle` replaces the
    /// initial title whenever the user changes tabs.
    var mainWindow: NSWindow?


    func applicationWillFinishLaunching(_ notification: Notification) {
        // Before any window or Dock tile appears, so a hidden icon never flashes.
        NSApp.setActivationPolicy(
            DockIconPreference.activationPolicy(showInDock: DockIconPreference.isShown())
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Recover files left by a crash, force-quit, or an older release before
        // installing hotkeys that could start a new recording.
        TemporaryRecordingFiles.discardAbandoned()

        // Create status item (menu bar icon)
        statusItemController = StatusItemController()

        // Build initial menu immediately so tray icon is clickable
        rebuildMenu()

        // Register Carbon hotkeys immediately (no Accessibility needed)
        // Then start polling for Accessibility permission for FN key
        startPermissionPolling()
    }

    /// Quit when the last window closes, but only while setup is unfinished.
    ///
    /// Voicr normally keeps running with no window open — it lives in the menu bar —
    /// so this returns false once onboarded. Before that, the app can't dictate at
    /// all, and leaving it running-but-unusable is worse than exiting: the user
    /// either completes onboarding or quits.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        let onboarded = appState?.isOnboarded == true
        if !onboarded {
            Log.app.notice("Onboarding dismissed before completion — quitting")
        }
        return !onboarded
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        if !flag { openMainWindow() }
        return true
    }

    func applicationShouldTerminate(
        _ sender: NSApplication
    ) -> NSApplication.TerminateReply {
        guard let appState, appState.requiresRecordingCleanupBeforeTermination else {
            return .terminateNow
        }
        guard !terminationCleanupInProgress else { return .terminateLater }

        terminationCleanupInProgress = true
        Task { [weak self] in
            await appState.prepareForTermination()
            self?.terminationCleanupInProgress = false
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionCheckTimer?.invalidate()
        engineSettingsCancellables.removeAll()
        // A normal quit is also a terminal recording event. Restore any output
        // route owned by the active mute session before the process exits.
        SystemVolumeController.shared.restore()
        statusItemController?.cleanup()
        HotKeyManager.shared.cleanup()
    }

    /// Called by VoicrDesktopApp after appState is set
    func setupStatusItem() {
        statusItemController?.onStatusChange = { [weak self] in
            self?.rebuildMenu()
        }
        observeEngineSettings()
        rebuildMenu()
    }

    /// The Status page observes EngineSettings through SwiftUI, but AppKit's
    /// tray menu is a snapshot. Rebuild it whenever language capabilities or
    /// preparation readiness change.
    private func observeEngineSettings() {
        guard engineSettingsCancellables.isEmpty else { return }
        EngineSettings.shared.$languageAvailability
            .dropFirst()
            .removeDuplicates()
            // @Published emits during mutation; hopping to the next main-queue
            // turn guarantees rebuildMenu reads the newly assigned value.
            .receive(on: DispatchQueue.main)
            .sink { [weak self] availability in
                Log.app.debug(
                    "Rebuilding tray menu for \(availability.codes.count, privacy: .public) transcription languages"
                )
                self?.rebuildMenu()
            }
            .store(in: &engineSettingsCancellables)

        EngineSettings.shared.$preparationState
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                Log.app.debug(
                    "Rebuilding tray menu for engine preparation state \(String(describing: state), privacy: .public)"
                )
                self?.rebuildMenu()
            }
            .store(in: &engineSettingsCancellables)
    }

    /// Called by AppState when recording status changes
    func updateStatusIcon(_ state: StatusItemController.VisualState) {
        statusItemController?.setStatus(state)
    }

    /// Shows or hides the Dock icon. The menu bar icon stays either way.
    func setShowInDock(_ shown: Bool) {
        DockIconPreference.store(shown)
        NSApp.setActivationPolicy(DockIconPreference.activationPolicy(showInDock: shown))
        // Changing the policy deactivates the app, which would drop the window
        // the user just toggled this in behind other apps.
        DispatchQueue.main.async { [weak self] in
            self?.openMainWindow()
        }
    }

    func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let mainWindow {
            if mainWindow.isMiniaturized { mainWindow.deminiaturize(nil) }
            mainWindow.makeKeyAndOrderFront(nil)
            return
        }
        // Fallback for the window we haven't been handed yet. Matches the initial
        // title only — once a tab is selected `navigationTitle` overwrites it, which
        // is exactly why `mainWindow` above exists.
        for window in NSApp.windows where window.title == "Voicr Desktop" {
            window.makeKeyAndOrderFront(nil)
            return
        }
    }

    /// Receives the `WindowGroup`'s window from `WindowAccessor`.
    func attachMainWindow(_ window: NSWindow) {
        guard mainWindow !== window else { return }
        mainWindow = window
        window.isReleasedWhenClosed = false

        // Don't let macOS restore this window's visibility. Voicr keeps running with
        // its window closed (it lives in the menu bar), so quitting in that state
        // would otherwise persist "no window" and the next launch would show nothing
        // at all — fatal now that the app requires onboarding before it can be used.
        window.isRestorable = false
    }

    // MARK: - Menu Building

    func rebuildMenu() {
        guard let statusItemController = statusItemController else { return }

        let menu = NSMenu()

        // Status text
        let statusMenuItem = NSMenuItem(title: statusText(), action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        menu.addItem(.separator())

        // Language submenu. Only the languages the active engine + model accept:
        // Apple Speech handles about ten, an English-only Whisper model exactly
        // one. Offering more here would let the user pick something that silently
        // never applies.
        let engineSettings = EngineSettings.shared
        let selectedLang = SettingsManager.shared.currentLanguage
        let currentLang = engineSettings.effectiveLanguage(selected: selectedLang)
        let currentLangName = SupportedLanguage.find(byCode: currentLang)?.name ?? currentLang
        let languageItem = NSMenuItem(title: currentLangName, action: nil, keyEquivalent: "")

        if engineSettings.shouldShowLanguagePicker {
            let languageMenu = NSMenu()
            let availableLangs = engineSettings.selectableLanguages()

            // Recent languages (excluding current, and anything the engine can't do)
            let availableCodes = Set(availableLangs.map(\.code))
            let recentCodes = fetchRecentLanguageCodes()
                .filter { $0 != currentLang && availableCodes.contains($0) }
            let recentLangs = recentCodes.compactMap { SupportedLanguage.find(byCode: $0) }
            if !recentLangs.isEmpty {
                let recentHeader = NSMenuItem(title: String(localized: "recent_languages"), action: nil, keyEquivalent: "")
                recentHeader.isEnabled = false
                languageMenu.addItem(recentHeader)
                for lang in recentLangs {
                    let item = NSMenuItem(title: lang.name, action: #selector(selectLanguage(_:)), keyEquivalent: "")
                    item.target = self
                    item.representedObject = lang.code
                    languageMenu.addItem(item)
                }
                languageMenu.addItem(.separator())
                let allHeader = NSMenuItem(title: String(localized: "all_languages"), action: nil, keyEquivalent: "")
                allHeader.isEnabled = false
                languageMenu.addItem(allHeader)
            }

            for lang in availableLangs {
                let item = NSMenuItem(title: lang.name, action: #selector(selectLanguage(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = lang.code
                if lang.code == currentLang {
                    item.state = .on
                }
                languageMenu.addItem(item)
            }
            languageItem.submenu = languageMenu
        } else {
            // An English-only Whisper model has no language choice. A disabled
            // top-level item reads as status text and, without a submenu, does not
            // show a misleading chevron.
            languageItem.isEnabled = false
        }
        menu.addItem(languageItem)

        // Copy Recent submenu
        if let recentRecordings = fetchRecentRecordings(), !recentRecordings.isEmpty {
            menu.addItem(.separator())
            let recentMenu = NSMenu()
            for (index, recording) in recentRecordings.enumerated() {
                let title = String(recording.content.prefix(20)) + (recording.content.count > 20 ? "..." : "")
                let item = NSMenuItem(title: title, action: #selector(copyRecording(_:)), keyEquivalent: "")
                item.target = self
                item.tag = index
                item.representedObject = recording.content
                recentMenu.addItem(item)
            }
            let recentItem = NSMenuItem(title: String(localized: "copy_recent"), action: nil, keyEquivalent: "")
            recentItem.submenu = recentMenu
            menu.addItem(recentItem)
        }

        // Save last to notes
        let saveNoteItem = NSMenuItem(title: String(localized: "save_last_to_notes"), action: #selector(saveLastToNotes), keyEquivalent: "n")
        saveNoteItem.target = self
        saveNoteItem.keyEquivalentModifierMask = [.command, .option]
        saveNoteItem.isEnabled = (fetchRecentRecordings()?.first != nil)
        menu.addItem(saveNoteItem)

        menu.addItem(.separator())

        // Open app
        let openItem = NSMenuItem(title: String(localized: "open_app"), action: #selector(openAppAction), keyEquivalent: "o")
        openItem.target = self
        openItem.keyEquivalentModifierMask = .command
        menu.addItem(openItem)

        menu.addItem(.separator())

        // Quit
        let quitItem = NSMenuItem(title: String(localized: "quit"), action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        quitItem.keyEquivalentModifierMask = .command
        menu.addItem(quitItem)

        statusItemController.statusItem.menu = menu
    }

    private func statusText() -> String {
        guard let appState = appState else { return "Voicr" }
        return StatusViewHelpers.menuBarStatusText(
            recordingStatus: appState.recordingStatus,
            enginePreparationState: EngineSettings.shared.preparationState
        )
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String else { return }
        guard let container = modelContainer else { return }

        let context = container.mainContext
        let appSettings = AppSettings.resolve(in: context)
        appSettings.updateLanguage(code)
        do {
            try context.save()
        } catch {
            Log.settings.error("selectLanguage: failed to save - \(error)")
        }
        let rules = (try? context.fetch(FetchDescriptor<Rule>())) ?? []
        SettingsManager.shared.sync(settings: appSettings, rules: rules)

        rebuildMenu()
        Task { await EngineSettings.shared.prepareActiveEngine() }
    }

    @objc private func saveLastToNotes() {
        guard let container = modelContainer else { return }
        let context = container.mainContext
        do {
            var descriptor = FetchDescriptor<Recording>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
            descriptor.fetchLimit = 1
            guard let lastRecording = try context.fetch(descriptor).first else { return }

            // Check if already saved as note (by content hash)
            let hash = Note.generateContentHash(lastRecording.content)
            let hashPredicate = #Predicate<Note> { $0.contentHash == hash }
            let existingCount = try context.fetchCount(FetchDescriptor(predicate: hashPredicate))
            if existingCount > 0 { return }

            let note = Note(content: lastRecording.content, sourceRecordingId: lastRecording.id)
            context.insert(note)
            try context.save()
        } catch {
            Log.app.error("saveLastToNotes: failed - \(error)")
        }
    }

    @objc private func copyRecording(_ sender: NSMenuItem) {
        guard let content = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
    }

    private func fetchRecentLanguageCodes() -> [String] {
        guard let container = modelContainer else { return [] }
        let context = container.mainContext
        let settings = AppSettings.resolve(in: context)
        return settings.recentLanguages
    }

    private func fetchRecentRecordings() -> [Recording]? {
        guard let container = modelContainer else { return nil }
        let context = container.mainContext
        var descriptor = FetchDescriptor<Recording>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        descriptor.fetchLimit = 20
        return try? context.fetch(descriptor)
    }

    @objc private func openAppAction() {
        openMainWindow()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    // MARK: - Permission Polling

    private func startPermissionPolling() {
        // Initialize hotkeys immediately (Carbon hotkeys work without Accessibility)
        initializeHotKeys()

        // Poll for Accessibility permission to enable FN key event tap
        permissionCheckTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkAccessibilityPermission()
            }
        }
    }

    private func checkAccessibilityPermission() {
        let isGranted = AXIsProcessTrusted()

        // Only react on state transitions to avoid repeated setup/cleanup work
        guard isGranted != lastAccessibilityGrantedState else { return }
        let previousState = lastAccessibilityGrantedState
        lastAccessibilityGrantedState = isGranted

        if isGranted {
            // Permission granted — set up event tap if not already done
            HotKeyManager.shared.setupEventTapIfNeeded()
            Log.hotkey.info("Accessibility permission granted, FN key active")
            // Stop polling; we'll resume only if we need to detect future changes.
            // Keep the timer running so we can also detect REVOKE while running.
            // (Polling every 2s is negligible cost.)
        } else if previousState == true {
            // Permission was revoked while app is running — tear down the tap
            Log.hotkey.warning("Accessibility permission revoked, FN key disabled")
            HotKeyManager.shared.cleanup()
        }
    }

    // MARK: - Hot Keys

    private func initializeHotKeys() {
        HotKeyManager.shared.setup()

        // FN key hold → dictation recording
        HotKeyManager.shared.onFnKeyDown = { [weak self] in
            Log.hotkey.debug("fn key DOWN - starting recording")
            Task { @MainActor in
                self?.appState?.startRecording()
            }
        }

        HotKeyManager.shared.onFnKeyUp = { [weak self] in
            Log.hotkey.debug("fn key UP - stopping recording")
            Task { @MainActor in
                self?.appState?.stopRecording()
            }
        }

        // Control+FN hold → note recording
        HotKeyManager.shared.onNoteModeDown = { [weak self] in
            Log.hotkey.debug("Control+FN hold - starting note recording")
            Task { @MainActor in
                self?.appState?.startRecording(mode: .note)
            }
        }

        HotKeyManager.shared.onNoteModeUp = { [weak self] in
            Log.hotkey.debug("Control+FN release - stopping note recording")
            Task { @MainActor in
                self?.appState?.stopRecording()
            }
        }

        // Option+Space triggers correction panel
        HotKeyManager.shared.onOptionSpace = {
            Task { @MainActor in
                CorrectionService.shared.triggerCorrection()
            }
        }

        // Snippet engine: forward typed characters and control-key resets.
        HotKeyManager.shared.onCharacterTyped = { string in
            Task { @MainActor in
                SnippetsService.shared.handleCharacters(string)
            }
        }

        HotKeyManager.shared.onTextInputReset = {
            Task { @MainActor in
                SnippetsService.shared.resetBuffer()
            }
        }
    }
}
