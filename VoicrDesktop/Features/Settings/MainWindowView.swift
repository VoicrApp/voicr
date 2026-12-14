import SwiftUI
import SwiftData

enum MainWindowTab: String, CaseIterable {
    case status
    case history
    case notes
    case rules
    case corrections
    case snippets
    case settings
    case howToUse
}

struct MainWindowView: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject private var updateService = UpdateService.shared
    @State private var showFeedbackSheet = false

    /// Bound to `AppState.mainWindowTab` so external code (e.g. the floating
    /// Learning Results panel) can switch tabs remotely.
    private var selectedTabBinding: Binding<MainWindowTab> {
        Binding(get: { appState.mainWindowTab }, set: { appState.mainWindowTab = $0 })
    }

    private var selectedTab: MainWindowTab { appState.mainWindowTab }

    @Query private var recordings: [Recording]
    @Query private var notes: [Note]
    @Query private var rules: [Rule]
    @Query private var corrections: [Correction]
    @Query private var snippets: [Snippet]
    @Query private var settingsArray: [AppSettings]

    // MARK: - Sidebar status helpers

    private var settings: AppSettings? { settingsArray.first }

    private var enabledRulesCount: Int {
        rules.filter(\.isEnabled).count
    }

    private var enabledCorrectionsCount: Int {
        corrections.filter(\.isEnabled).count
    }

    private var enabledSnippetsCount: Int {
        snippets.filter(\.isEnabled).count
    }

    private var snippetsMasterOn: Bool {
        settings?.snippetsEnabled ?? true
    }

    // Each tuple: (isActive: Bool, tooltipKey: String?). Tooltip key only
    // surfaces a tooltip when the dot is gray — explains the reason.
    private var rulesStatus: (Bool, String?) {
        if enabledRulesCount == 0 { return (false, "no_rules") }
        return (true, nil)
    }

    private var correctionsStatus: (Bool, String?) {
        if enabledCorrectionsCount == 0 { return (false, "no_corrections") }
        return (true, nil)
    }

    private var snippetsStatus: (Bool, String?) {
        if !snippetsMasterOn { return (false, "snippets_disabled_title") }
        if enabledSnippetsCount == 0 { return (false, "snippets_empty_title") }
        return (true, nil)
    }

    var body: some View {
        NavigationSplitView {
            // Sidebar
            VStack(spacing: 0) {
                List(selection: selectedTabBinding) {
                    Label("status", systemImage: "waveform")
                        .tag(MainWindowTab.status)

                    Section("dictation") {
                        SidebarItem(
                            title: String(localized: "history"),
                            icon: "clock",
                            count: recordings.count,
                            tab: .history,
                            selectedTab: selectedTabBinding
                        )

                        SidebarItem(
                            title: String(localized: "notes"),
                            icon: "note.text",
                            count: notes.count,
                            tab: .notes,
                            selectedTab: selectedTabBinding
                        )

                        SidebarItem(
                            title: String(localized: "rules"),
                            icon: "list.bullet.rectangle",
                            count: rules.count,
                            tab: .rules,
                            selectedTab: selectedTabBinding,
                            isActive: rulesStatus.0,
                            tooltipKey: rulesStatus.1
                        )
                    }

                    Section("writing") {
                        SidebarItem(
                            title: String(localized: "corrections"),
                            icon: "pencil.and.outline",
                            count: corrections.count,
                            tab: .corrections,
                            selectedTab: selectedTabBinding,
                            isActive: correctionsStatus.0,
                            tooltipKey: correctionsStatus.1
                        )

                        SidebarItem(
                            title: String(localized: "snippets"),
                            icon: "text.append",
                            count: snippets.count,
                            tab: .snippets,
                            selectedTab: selectedTabBinding,
                            isActive: snippetsStatus.0,
                            tooltipKey: snippetsStatus.1
                        )
                    }

                    Section {
                        Label("settings", systemImage: "gear")
                            .tag(MainWindowTab.settings)
                        Label(String(localized: "how_to_use"), systemImage: "questionmark.circle")
                            .tag(MainWindowTab.howToUse)
                    }
                }
                .listStyle(.sidebar)

                Divider()

                if updateService.availableUpdate != nil {
                    // Update available — replaces feedback
                    Button {
                        updateService.shouldShowModal = true
                    } label: {
                        Label(String(localized: "update_available"), systemImage: "arrow.down.app")
                            .foregroundStyle(.blue)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                } else {
                    // Feedback button at bottom
                    Button {
                        showFeedbackSheet = true
                    } label: {
                        Label(String(localized: "send_feedback"), systemImage: "envelope")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            .frame(minWidth: 180)
        } detail: {
            // Content
            VStack(spacing: 0) {
                if !appState.storeHealthy {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                        Text("Data store issue detected. Some data may not load correctly. Try restarting the app.")
                            .font(.caption)
                        Spacer()
                    }
                    .padding(10)
                    .background(Color.red.opacity(0.1))
                }

            Group {
                switch selectedTab {
                case .status:
                    StatusView()
                        .environmentObject(appState)
                case .history:
                    HistoryView()
                case .notes:
                    NotesView()
                case .rules:
                    RulesView()
                case .corrections:
                    CorrectionsView()
                case .snippets:
                    SnippetsView()
                case .settings:
                    SettingsView()
                case .howToUse:
                    HowToUseView()
                }
            }
            .frame(minWidth: 400, minHeight: 400)
            } // VStack
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 600, minHeight: 500)
        .sheet(isPresented: $showFeedbackSheet) {
            FeedbackSheet()
        }
        .sheet(isPresented: $updateService.shouldShowModal) {
            UpdateModal()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            updateService.checkIfNeeded()
        }
    }
}

// MARK: - Sidebar Item with Badge

struct SidebarItem: View {
    let title: String
    let icon: String
    let count: Int
    let tab: MainWindowTab
    @Binding var selectedTab: MainWindowTab
    /// Optional status indicator. When non-nil, a 6pt circle is rendered at
    /// the trailing edge — green when `true`, gray when `false`. Skip this
    /// argument for passive items (History, Notes, Status, etc.) where an
    /// active/inactive distinction doesn't make sense.
    var isActive: Bool? = nil
    /// Localized-string key shown on hover when the dot is gray. Nil tooltip
    /// when the item is active (no need to explain "things are working").
    var tooltipKey: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            Label(title, systemImage: icon)
            Spacer()
            if let isActive {
                Circle()
                    .fill(isActive ? Color.green : Color.secondary.opacity(0.5))
                    .frame(width: 6, height: 6)
                    .help(isActive ? "" : (tooltipKey.map { String(localized: String.LocalizationValue($0)) } ?? ""))
            }
            Text("\(count)")
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(Color.secondary.opacity(0.15))
                )
        }
        .tag(tab)
    }
}

#Preview {
    MainWindowView()
        .environmentObject(AppState())
}
