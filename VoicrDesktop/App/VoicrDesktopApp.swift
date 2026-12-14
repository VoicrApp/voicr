import SwiftUI
import SwiftData

@main
struct VoicrDesktopApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Recording.self,
            Note.self,
            Rule.self,
            Correction.self,
            Snippet.self,
            AppSettings.self,
        ])

        // Use an explicit namespaced store URL. The default SwiftData path
        // (~/Library/Application Support/default.store) is shared with other
        // non-sandboxed system processes (e.g. com.apple.icloudmailagent) that
        // also use SwiftData with default configuration — they will run
        // lightweight migrations on this file and destroy our data.
        let storeURL: URL = {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("VoicrDesktop", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir.appendingPathComponent("VoicrDesktop.sqlite")
        }()

        let modelConfiguration = ModelConfiguration(schema: schema, url: storeURL)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    @StateObject private var appState = AppState()

    var body: some Scene {
        // Main Window
        WindowGroup("Voicr Desktop") {
            RootView(modelContext: sharedModelContainer.mainContext)
                .environmentObject(appState)
                .modelContainer(sharedModelContainer)
                // Hand the window to the delegate: a WindowGroup exposes no handle,
                // and it can't be found by title once navigationTitle renames it.
                .background(WindowAccessor { window in
                    appDelegate.attachMainWindow(window)
                })
                .onAppear {
                    setupAppDelegateReferences()
                }
        }
        .handlesExternalEvents(matching: [])
        .modelContainer(sharedModelContainer)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1080, height: 720)
        .defaultPosition(.center)
        .commands {
            CommandGroup(replacing: .newItem) { }
        }
    }

    private func setupAppDelegateReferences() {
        appDelegate.appState = appState
        appDelegate.modelContainer = sharedModelContainer
        appState.appDelegate = appDelegate
        appState.modelContainer = sharedModelContainer

        // Set up status item observation + menu
        appDelegate.setupStatusItem()

        // Give a fresh profile useful Option+Space actions immediately. The
        // one-time marker preserves existing lists and respects later deletion.
        DefaultCorrections.seedIfNeeded(in: sharedModelContainer.mainContext)

        // Configure CorrectionService
        CorrectionService.shared.configure(modelContainer: sharedModelContainer)

        // Configure SnippetsService (needs container for fetch + appState for recording gate)
        SnippetsService.shared.configure(modelContainer: sharedModelContainer, appState: appState)

        // Sync settings and rules to SettingsManager
        syncSettingsManager()

        // Verify store integrity and create backup on launch
        let healthy = StoreHealthCheck.verify(container: sharedModelContainer)
        appState.storeHealthy = healthy
        if healthy {
            StoreHealthCheck.backupStore()
        } else {
            Log.app.error("Store health check FAILED on launch — data may be corrupted")
        }

        // Warm up the audio input so the first FN-press recording starts instantly.
        // Without this, the initial record() call can take 0.5–2s to activate
        // CoreAudio, dropping the start of the user's first dictation.
        Task.detached(priority: .utility) { [appState] in
            await appState.recordingService.warmUp()
        }

        // Resolve which languages the configured engine accepts, so the pickers and
        // the menu-bar submenu are correct from the first frame.
        Task {
            await EngineSettings.shared.refreshLanguageAvailability()
        }

        // Decide what the window shows. First launch — or an upgrade from 2.x, which
        // had no onboarding and so has no local model on disk — lands on onboarding.
        appState.isOnboarded = AppState.resolveIsOnboarded(in: sharedModelContainer.mainContext)

        // Engine loading must never sit between key release and pasted text. Once
        // setup exists, load the selected engine now and keep it resident until
        // the user explicitly changes or deletes it.
        if appState.isOnboarded {
            Task { await EngineSettings.shared.prepareActiveEngine() }
        }
    }

    @MainActor
    private func syncSettingsManager() {
        let context = sharedModelContainer.mainContext
        let appSettings = AppSettings.resolve(in: context)
        let rules = (try? context.fetch(FetchDescriptor<Rule>())) ?? []
        SettingsManager.shared.sync(settings: appSettings, rules: rules)
    }
}
