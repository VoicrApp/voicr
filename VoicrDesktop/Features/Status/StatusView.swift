import SwiftUI
import SwiftData
import AVFoundation

// MARK: - Status View

struct StatusView: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject private var engineSettings = EngineSettings.shared
    @ObservedObject private var aiEngine = AIEngine.shared
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Recording.createdAt, order: .reverse) private var recordings: [Recording]
    @Query(sort: \Note.createdAt, order: .reverse) private var notes: [Note]
    @Query private var rules: [Rule]
    @Query private var settings: [AppSettings]

    @State private var microphoneGranted = false
    @State private var accessibilityGranted = false
    @State private var showLanguagePicker = false
    @State private var showTranslationInfo = false

    private var recentRecordings: [Recording] {
        Array(recordings.prefix(3))
    }

    private var showTranslation: Bool {
        engineSettings.isTranslationActive(
            selectedLanguage: settings.first?.language ?? "en"
        )
    }

    /// The language actually used for transcription. Differs from the stored
    /// selection when the active engine can't do it (e.g. German selected, then
    /// the user switches to an English-only Whisper model) — the toolbar shows
    /// what will really happen, not a stale preference.
    private var effectiveLanguageCode: String {
        engineSettings.effectiveLanguage(selected: settings.first?.language ?? "en")
    }

    private var currentLanguage: SupportedLanguage? {
        SupportedLanguage.find(byCode: effectiveLanguageCode)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                // Hero section with status
                HeroSectionView(
                    recordingStatus: appState.recordingStatus,
                    enginePreparationState: engineSettings.preparationState,
                    microphoneGranted: microphoneGranted,
                    accessibilityGranted: accessibilityGranted
                )

                // Permissions (only if needed)
                if !microphoneGranted || !accessibilityGranted {
                    PermissionsSectionView(
                        microphoneGranted: microphoneGranted,
                        accessibilityGranted: accessibilityGranted,
                        onRequestMicrophone: requestMicrophonePermission,
                        onRequestAccessibility: requestAccessibilityPermission
                    )
                }

                // No AI engine — say so here rather than only during setup, which the
                // user sees once. Dictation still works; polishing, Rules and
                // Corrections don't, and that shouldn't be a silent surprise.
                if !aiEngine.isConfigured {
                    noAIEngineBanner
                }

                // Recent activity (minimal)
                if !recentRecordings.isEmpty {
                    RecentSectionView(recordings: recentRecordings)
                }

                Spacer(minLength: 20)
            }
            .padding(32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle(String(localized: "status"))
        .toolbar {
            ToolbarItem(placement: .principal) {
                // With an English-only Whisper model there is exactly one possible
                // language, so the control becomes a label rather than a menu that
                // opens onto a single choice.
                if engineSettings.shouldShowLanguagePicker {
                    Button {
                        showLanguagePicker = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "globe")
                            if let currentLang = currentLanguage {
                                Text(currentLang.nativeName)
                            }
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9))
                        }
                    }
                    .popover(isPresented: $showLanguagePicker) {
                        LanguagePickerSheet(
                            currentCode: effectiveLanguageCode,
                            recentLanguageCodes: settings.first?.recentLanguages ?? [],
                            availableLanguages: engineSettings.selectableLanguages(),
                            showsEngineRestrictionNote: engineSettings.engine == .appleSpeech,
                            onSelect: { code in
                                selectLanguage(code)
                                showLanguagePicker = false
                            },
                            onDismiss: { showLanguagePicker = false }
                        )
                    }
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "globe")
                        if let fixed = SupportedLanguage.find(byCode: effectiveLanguageCode) {
                            Text(fixed.nativeName)
                        }
                    }
                    .padding(.horizontal, 8)
                    .foregroundStyle(.secondary)
                }
            }

            if showTranslation {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showTranslationInfo.toggle()
                    } label: {
                        Image(systemName: "translate")
                    }
                    .popover(isPresented: $showTranslationInfo, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Image(systemName: "translate")
                                    .font(.system(size: 16))
                                    .foregroundStyle(.blue)
                                Text(String(localized: "translation_active"))
                                    .font(.system(size: 14, weight: .semibold))
                            }

                            Text(String(localized: "translation_description"))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(16)
                        .frame(width: 260)
                    }
                }
            }
        }
        .onAppear {
            checkPermissions()
            syncSettingsManager()
            Task { await engineSettings.refreshLanguageAvailability() }
        }
        .onChange(of: rules) { _, _ in
            syncSettingsManager()
        }
        .onChange(of: settings) { _, _ in
            syncSettingsManager()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            checkPermissions()
        }
    }

    private var noAIEngineBanner: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 16))
                .foregroundStyle(Color.accentColor)

            VStack(alignment: .leading, spacing: 3) {
                Text(String(localized: "status_no_ai_title"))
                    .font(.system(size: 13, weight: .semibold))
                Text(String(localized: "status_no_ai_description"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button(String(localized: "status_no_ai_action")) {
                appState.mainWindowTab = .settings
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.accentColor.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.20), lineWidth: 1)
        )
    }

    private func syncSettingsManager() {
        let resolved = AppSettings.resolve(in: modelContext)
        SettingsManager.shared.sync(settings: resolved, rules: rules)
    }

    private func checkPermissions() {
        microphoneGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        accessibilityGranted = AXIsProcessTrusted()
    }

    private func requestMicrophonePermission() {
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async {
                microphoneGranted = granted
            }
        }
    }

    private func requestAccessibilityPermission() {
        HotKeyManager.requestAccessibilityPermission()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            accessibilityGranted = AXIsProcessTrusted()
        }
    }

    private func selectLanguage(_ code: String) {
        let appSettings = AppSettings.resolve(in: modelContext)
        appSettings.updateLanguage(code)
        do {
            try modelContext.save()
        } catch {
            Log.settings.error("selectLanguage: failed to save - \(error)")
        }
        SettingsManager.shared.sync(settings: appSettings, rules: rules)
        appState.appDelegate?.rebuildMenu()
        Task { await engineSettings.prepareActiveEngine() }
    }
}
