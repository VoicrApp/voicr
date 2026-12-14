import SwiftUI
import SwiftData

struct RulesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Rule.name) private var rules: [Rule]
    @ObservedObject private var aiEngine = AIEngine.shared

    @State private var selectedRule: Rule?
    @State private var showingNewRule = false

    var body: some View {
        VStack(spacing: 0) {
            if !aiEngine.isConfigured {
                AINotConfiguredBanner(
                    title: String(localized: "rules_needs_ai"),
                    message: String(localized: "rules_needs_ai_description"),
                    style: .bar
                )
            }

            HSplitView {
                // List
                listView
                    .frame(minWidth: 250, maxWidth: 350)

                // Detail
                if let rule = selectedRule {
                    RuleDetailView(rule: rule) {
                        deleteRule(rule)
                    }
                } else {
                    emptyDetailView
                }
            }
        }
        .navigationTitle("rules")
        // When the banner is showing, hide the toolbar's own background so the
        // orange tint bleeds up through the title bar — gives the "this pane is
        // in a special state" look across the whole top instead of a thin band.
        .toolbarBackground(aiEngine.isConfigured ? .automatic : .hidden, for: .windowToolbar)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingNewRule = true
                } label: {
                    Label("add_rule", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingNewRule) {
            RuleEditorSheet(rule: nil) { newRule in
                modelContext.insert(newRule)
                do {
                    try modelContext.save()
                } catch {
                    Log.rules.error("Failed to save new rule: \(error)")
                }
                selectedRule = newRule
                syncRulesToSettingsManager()
            }
        }
        .onChange(of: rules) { _, _ in
            syncRulesToSettingsManager()
        }
    }

    private func syncRulesToSettingsManager() {
        let settings = AppSettings.resolve(in: modelContext)
        SettingsManager.shared.sync(settings: settings, rules: rules)
    }

    @ViewBuilder
    private var listView: some View {
        List(selection: $selectedRule) {
            ForEach(rules) { rule in
                RuleRow(rule: rule)
                    .tag(rule)
            }
        }
        .listStyle(.inset)
        .overlay {
            if rules.isEmpty {
                ContentUnavailableView {
                    Text("no_rules")
                } description: {
                    Text("no_rules_description")
                } actions: {
                    Button("create_rule") {
                        showingNewRule = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    @ViewBuilder
    private var emptyDetailView: some View {
        Text("select_rule")
            .font(.title)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func deleteRule(_ rule: Rule) {
        if selectedRule?.id == rule.id {
            selectedRule = nil
        }
        modelContext.delete(rule)
        do {
            try modelContext.save()
        } catch {
            Log.rules.error("Failed to save after rule delete: \(error)")
        }
    }
}

// MARK: - Rule Row

struct RuleRow: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var rule: Rule

    var body: some View {
        HStack(spacing: 10) {
            AppIconView(bundleId: rule.target)
                .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(rule.name)
                    .fontWeight(.medium)
                    .foregroundStyle(rule.isEnabled ? .primary : .secondary)

                Text(rule.prompt)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer()

            Toggle("", isOn: $rule.isEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .onChange(of: rule.isEnabled) {
                    do {
                        try modelContext.save()
                    } catch {
                        Log.rules.error("Failed to save rule toggle: \(error)")
                    }
                }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Rule Detail View

struct RuleDetailView: View {
    let rule: Rule
    let onDelete: () -> Void

    @State private var showingEditor = false
    @State private var showingDeleteConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text(rule.name)
                    .font(.headline)

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        showingEditor = true
                    } label: {
                        Label("edit", systemImage: "pencil")
                    }
                    .buttonStyle(.bordered)

                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("delete", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
            .alert("delete_rule", isPresented: $showingDeleteConfirmation) {
                Button("cancel", role: .cancel) { }
                Button("delete", role: .destructive) {
                    onDelete()
                }
            } message: {
                Text("delete_rule_confirmation \(rule.name)")
            }

            Divider()

            // Prompt
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("prompt")
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)

                        Text(rule.prompt)
                            .font(.body)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.primary.opacity(0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("created")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(rule.createdAt, style: .date)
                            .font(.caption)
                    }

                    if rule.updatedAt != rule.createdAt {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("updated")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(rule.updatedAt, style: .date)
                                .font(.caption)
                        }
                    }
                }
                .padding()
            }
        }
        .sheet(isPresented: $showingEditor) {
            RuleEditorSheet(rule: rule) { _ in }
        }
    }
}

// MARK: - Rule Editor Sheet

struct RuleEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let rule: Rule?
    let onCreate: (Rule) -> Void

    @State private var appBundleId = ""
    @State private var appName = ""
    @State private var prompt = ""

    private var isEditing: Bool { rule != nil }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("cancel") {
                    dismiss()
                }
                .keyboardShortcut(.escape, modifiers: [])

                Spacer()

                Text(isEditing ? "edit_rule" : "new_rule")
                    .font(.headline)

                Spacer()

                Button("save") {
                    save()
                    dismiss()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(!isValid)
            }
            .padding()

            Divider()

            ScrollView {
                VStack(spacing: 24) {
                    // App selection area
                    appSelectionArea

                    // Prompt section
                    promptSection
                }
                .padding(24)
            }
        }
        .frame(width: 520, height: 400)
        .onAppear {
            if let rule = rule {
                appBundleId = rule.target
                appName = rule.name
                prompt = rule.prompt
            }
        }
    }

    // MARK: - App Selection Area

    private var appSelectionArea: some View {
        Button {
            chooseApp()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if appName.isEmpty {
                        Text("choose_app")
                            .font(.headline)
                            .foregroundStyle(.primary)

                        Text("click_to_select_app")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(appName)
                            .font(.headline)
                            .foregroundStyle(.primary)

                        Text("click_to_change_app")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if appBundleId.isEmpty {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(nsColor: .separatorColor).opacity(0.3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                        )
                        .frame(width: 48, height: 48)
                } else {
                    AppIconView(bundleId: appBundleId)
                        .frame(width: 48, height: 48)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 80)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Prompt Section

    private var promptSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("prompt_style")
                .font(.subheadline)
                .fontWeight(.medium)

            Text("prompt_style_description")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextEditor(text: $prompt)
                .font(.body)
                .frame(height: 100)
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                )

            HStack {
                Spacer()
                Text("\(prompt.count)/500")
                    .font(.caption)
                    .foregroundStyle(prompt.count > 500 ? .red : .secondary)
            }
        }
    }

    // MARK: - Validation

    private var isValid: Bool {
        RuleValidation.isValid(appBundleId: appBundleId, prompt: prompt)
    }

    // MARK: - Save

    private func save() {
        if let rule = rule {
            // Update existing
            rule.name = appName
            rule.target = appBundleId
            rule.prompt = prompt.trimmingCharacters(in: .whitespaces)
            rule.updatedAt = Date()
            do {
                try modelContext.save()
            } catch {
                Log.rules.error("Failed to save rule edit: \(error)")
            }
        } else {
            // Create new
            let newRule = Rule(
                name: appName,
                target: appBundleId,
                prompt: prompt.trimmingCharacters(in: .whitespaces)
            )
            onCreate(newRule)
        }
    }

    // MARK: - App Picker

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.message = String(localized: "select_app_message")

        if panel.runModal() == .OK, let url = panel.url {
            if let bundle = Bundle(url: url), let bundleId = bundle.bundleIdentifier {
                appBundleId = bundleId
                // Get localized name first, fallback to bundle name
                appName = FileManager.default.displayName(atPath: url.path)
                    .replacingOccurrences(of: ".app", with: "")
                // If displayName returns just filename, try bundle info
                if appName == url.lastPathComponent.replacingOccurrences(of: ".app", with: "") {
                    appName = bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String
                        ?? bundle.localizedInfoDictionary?["CFBundleName"] as? String
                        ?? bundle.infoDictionary?["CFBundleDisplayName"] as? String
                        ?? bundle.infoDictionary?["CFBundleName"] as? String
                        ?? appName
                }
            }
        }
    }
}

// MARK: - App Icon View

struct AppIconView: View {
    let bundleId: String

    var body: some View {
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: "app")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    RulesView()
}
