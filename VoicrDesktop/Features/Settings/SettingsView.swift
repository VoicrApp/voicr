import SwiftUI
import SwiftData
import ServiceManagement

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query private var settingsArray: [AppSettings]
    @ObservedObject private var updateService = UpdateService.shared
    @State private var launchAtLogin = false
    @State private var showInDock = DockIconPreference.isShown()
    @State private var defaultPrompt = String(localized: "default_prompt_value")
    @State private var skipPolishingForDefault = false
    @State private var muteAudioWhileRecording = true
    @State private var snippetsEnabled = true
    @State private var showLicenses = false
    @ObservedObject private var aiEngine = AIEngine.shared

    private var settings: AppSettings? {
        settingsArray.first
    }

    /// The default prompt can't do anything without an engine to run it.
    private var isDefaultPromptInert: Bool {
        !aiEngine.isConfigured
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // General Section
                SettingsSection(title: String(localized: "general")) {
                    VStack(spacing: 0) {
                        SettingsRow {
                            HStack {
                                SettingsIcon(icon: "power", color: .blue)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("launch_at_login")
                                        .font(.body)
                                    Text("launch_at_login_description")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Toggle("", isOn: $launchAtLogin)
                                    .toggleStyle(.switch)
                                    .labelsHidden()
                                    .onChange(of: launchAtLogin) { _, newValue in
                                        setLaunchAtLogin(newValue)
                                        settings?.launchAtLogin = newValue
                                        do {
                                            try modelContext.save()
                                        } catch {
                                            Log.settings.error("Failed to save launchAtLogin: \(error)")
                                        }
                                    }
                            }
                        }

                        Divider()

                        SettingsRow {
                            HStack {
                                SettingsIcon(icon: "dock.rectangle", color: .teal)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("show_in_dock")
                                        .font(.body)
                                    Text("show_in_dock_description")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Toggle("", isOn: $showInDock)
                                    .toggleStyle(.switch)
                                    .labelsHidden()
                                    .onChange(of: showInDock) { _, newValue in
                                        appState.appDelegate?.setShowInDock(newValue)
                                    }
                            }
                        }

                        Divider()

                        SettingsRow {
                            HStack {
                                SettingsIcon(icon: "speaker.slash.fill", color: .red)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("mute_audio_while_recording")
                                        .font(.body)
                                    Text("mute_audio_while_recording_description")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Toggle("", isOn: $muteAudioWhileRecording)
                                    .toggleStyle(.switch)
                                    .labelsHidden()
                                    .onChange(of: muteAudioWhileRecording) { _, newValue in
                                        settings?.muteAudioWhileRecording = newValue
                                        do {
                                            try modelContext.save()
                                        } catch {
                                            Log.settings.error("Failed to save muteAudioWhileRecording: \(error)")
                                        }
                                        syncSettingsManager()
                                    }
                            }
                        }

                        Divider()

                        SettingsRow {
                            HStack {
                                SettingsIcon(icon: "text.append", color: .indigo)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("enable_snippets")
                                        .font(.body)
                                    Text("enable_snippets_description")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Toggle("", isOn: $snippetsEnabled)
                                    .toggleStyle(.switch)
                                    .labelsHidden()
                                    .onChange(of: snippetsEnabled) { _, newValue in
                                        settings?.snippetsEnabled = newValue
                                        do {
                                            try modelContext.save()
                                        } catch {
                                            Log.settings.error("Failed to save snippetsEnabled: \(error)")
                                        }
                                    }
                            }
                        }
                    }
                }

                TranscriptionSettingsSection()

                AIEngineSettingsSection()

                PrivacySettingsSection()

                // Dictation Mode Section
                SettingsSection(title: String(localized: "dictation_mode")) {
                    VStack(spacing: 0) {
                        SettingsRow {
                            HStack {
                                SettingsIcon(icon: "text.quote", color: .purple)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("skip_polishing_for_default")
                                        .font(.body)
                                    Text("skip_polishing_description")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Toggle("", isOn: skipPolishingBinding)
                                    .toggleStyle(.switch)
                                    .labelsHidden()
                            }
                        }
                    }
                }

                // Prompt Section. Hidden when the user has chosen pure
                // dictation, since nothing would apply the prompt.
                if !skipPolishingForDefault {
                    SettingsSection(title: String(localized: "default_prompt")) {
                        VStack(alignment: .leading, spacing: 12) {
                            // Without an engine the prompt is inert — dictation pastes
                            // the raw transcript. Say so and offer the fix rather than
                            // leaving a live editor that changes nothing.
                            if !aiEngine.isConfigured {
                                AINotConfiguredBanner(
                                    title: String(localized: "default_prompt_needs_ai"),
                                    message: String(localized: "default_prompt_needs_ai_description")
                                )
                            }

                            Text("default_prompt_description")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            TextEditor(text: defaultPromptBinding)
                                .font(.body)
                                .scrollContentBackground(.hidden)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color(nsColor: .textBackgroundColor))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                                )
                                .frame(height: 100)
                                .disabled(isDefaultPromptInert)
                                .opacity(isDefaultPromptInert ? 0.5 : 1.0)

                            HStack {
                                Text("\(defaultPrompt.count)/\(DefaultPromptValidation.maxLength)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                Spacer()

                                Button(String(localized: "reset_to_default")) {
                                    setDefaultPrompt(String(localized: "default_prompt_value"))
                                }
                                .buttonStyle(.plain)
                                .font(.caption)
                                .foregroundStyle(.blue)
                                .disabled(isDefaultPromptInert)
                            }
                        }
                        .padding(16)
                    }
                }

                SettingsSection(title: String(localized: "settings_setup")) {
                    SettingsRow {
                        HStack {
                            SettingsIcon(icon: "arrow.clockwise", color: .orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(String(localized: "settings_rerun_setup"))
                                    .font(.body)
                                Text(String(localized: "settings_rerun_setup_hint"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                            Button(String(localized: "settings_rerun_setup_action")) {
                                appState.isOnboarded = false
                            }
                            .controlSize(.small)
                        }
                    }
                }

                // About Section
                SettingsSection(title: String(localized: "about")) {
                    VStack(spacing: 0) {
                        SettingsRow {
                            HStack {
                                SettingsIcon(icon: "info.circle", color: .gray)
                                Text("version")
                                Spacer()
                                Text(appVersion)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if let update = updateService.availableUpdate {
                            Divider().padding(.leading, 44)

                            SettingsRow {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        SettingsIcon(icon: "arrow.down.app", color: .blue)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("update_available")
                                                .font(.body)
                                            Text("update_version \(update.versionName)")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button(String(localized: "download_update")) {
                                            updateService.openDownloadPage()
                                        }
                                        .controlSize(.small)
                                        .buttonStyle(.borderedProminent)
                                    }

                                    VStack(alignment: .leading, spacing: 4) {
                                        ForEach(update.changelog, id: \.self) { item in
                                            HStack(alignment: .top, spacing: 6) {
                                                Text("•")
                                                    .foregroundStyle(.secondary)
                                                    .font(.caption)
                                                Text(item)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Divider()
                            .padding(.leading, 44)

                        SettingsLinkRow(
                            icon: "globe",
                            color: .blue,
                            title: String(localized: "website"),
                            url: AppLinks.website
                        )

                        Divider()
                            .padding(.leading, 44)

                        SettingsLinkRow(
                            icon: "hand.raised",
                            color: .green,
                            title: String(localized: "privacy_policy"),
                            url: AppLinks.privacy
                        )

                        Divider()
                            .padding(.leading, 44)

                        SettingsLinkRow(
                            icon: "doc.text",
                            color: .orange,
                            title: String(localized: "terms_of_service"),
                            url: AppLinks.terms
                        )

                        Divider()
                            .padding(.leading, 44)

                        SettingsLinkRow(
                            icon: "chevron.left.forwardslash.chevron.right",
                            color: .purple,
                            title: String(localized: "source_code"),
                            url: AppLinks.sourceCode
                        )

                        Divider()
                            .padding(.leading, 44)

                        Button {
                            showLicenses = true
                        } label: {
                            HStack {
                                SettingsIcon(icon: "text.book.closed", color: .gray)
                                Text("open_source_licenses")
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 20)
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle(String(localized: "settings"))
        .sheet(isPresented: $showLicenses) {
            AcknowledgementsSheet()
        }
        .onAppear {
            let resolved = AppSettings.resolve(in: modelContext)
            launchAtLogin = resolved.launchAtLogin
            defaultPrompt = resolved.defaultPrompt
            skipPolishingForDefault = resolved.skipPolishingForDefault
            muteAudioWhileRecording = resolved.muteAudioWhileRecording
            snippetsEnabled = resolved.snippetsEnabled
        }
    }

    private func syncSettingsManager() {
        let rules = (try? modelContext.fetch(FetchDescriptor<Rule>())) ?? []
        SettingsManager.shared.sync(settings: settings, rules: rules)
    }

    private var skipPolishingBinding: Binding<Bool> {
        Binding(
            get: { skipPolishingForDefault },
            set: { newValue in
                skipPolishingForDefault = newValue
                settings?.skipPolishingForDefault = newValue
                do {
                    try modelContext.save()
                } catch {
                    Log.settings.error("Failed to save skipPolishing: \(error)")
                }
                syncSettingsManager()
            }
        )
    }

    private var defaultPromptBinding: Binding<String> {
        Binding(
            get: { defaultPrompt },
            set: { setDefaultPrompt($0) }
        )
    }

    private func setDefaultPrompt(_ value: String) {
        let clamped = DefaultPromptValidation.clamped(value)
        guard clamped != defaultPrompt else { return }

        defaultPrompt = clamped
        settings?.updateDefaultPrompt(clamped)
        do {
            try modelContext.save()
        } catch {
            Log.settings.error("Failed to save defaultPrompt: \(error)")
        }
        syncSettingsManager()
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            Log.settings.error("Failed to set launch at login: \(error)")
        }
    }
}

// MARK: - Settings Section

struct SettingsSection<Content: View>: View {
    let title: String
    var badge: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title.uppercased())
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
                if let badge {
                    Text(badge.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.indigo.opacity(0.15)))
                        .foregroundStyle(.indigo)
                }
            }
            .padding(.leading, 4)

            content
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
                )
        }
    }
}

// MARK: - Settings Row

struct SettingsRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
    }
}

// MARK: - Settings Icon

struct SettingsIcon: View {
    let icon: String
    let color: Color

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 14))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(color)
            )
    }
}

// MARK: - Settings Link Row

struct SettingsLinkRow: View {
    let icon: String
    let color: Color
    let title: String
    let url: String

    var body: some View {
        Link(destination: URL(string: url)!) {
            HStack {
                SettingsIcon(icon: icon, color: color)
                Text(title)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    SettingsView()
}
