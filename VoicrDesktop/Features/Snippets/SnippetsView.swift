import SwiftUI
import SwiftData

struct SnippetsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Snippet.createdAt) private var snippets: [Snippet]
    @Query private var settingsArray: [AppSettings]

    @State private var selectedSnippet: Snippet?
    @State private var showingNewSnippet = false

    private var snippetsEnabled: Bool {
        settingsArray.first?.snippetsEnabled ?? true
    }

    var body: some View {
        VStack(spacing: 0) {
            if !snippetsEnabled {
                disabledBanner
            }

            HSplitView {
                listView
                    .frame(minWidth: 250, maxWidth: 350)

                if let snippet = selectedSnippet {
                    SnippetDetailView(snippet: snippet) {
                        deleteSnippet(snippet)
                    }
                } else {
                    emptyDetailView
                }
            }
        }
        .navigationTitle("snippets")
        // When the disabled banner is showing, hide the toolbar's own
        // background so the orange tint bleeds up through the title bar.
        .toolbarBackground(snippetsEnabled ? .automatic : .hidden, for: .windowToolbar)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingNewSnippet = true
                } label: {
                    Label("new_snippet", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingNewSnippet) {
            SnippetEditorSheet(snippet: nil, existingTriggers: snippets.map(\.trigger)) { newSnippet in
                modelContext.insert(newSnippet)
                do {
                    try modelContext.save()
                } catch {
                    Log.snippets.error("Failed to save new snippet: \(error)")
                }
                selectedSnippet = newSnippet
            }
        }
    }

    @ViewBuilder
    private var disabledBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("snippets_disabled_title")
                    .font(.body)
                    .fontWeight(.medium)
                Text("snippets_disabled_description")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("enable") {
                enableSnippets()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.10))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(height: 1)
        }
    }

    private func enableSnippets() {
        let settings = AppSettings.resolve(in: modelContext)
        settings.snippetsEnabled = true
        do {
            try modelContext.save()
        } catch {
            Log.snippets.error("Failed to enable snippets from banner: \(error)")
        }
    }

    @ViewBuilder
    private var listView: some View {
        List(selection: $selectedSnippet) {
            ForEach(snippets) { snippet in
                SnippetRow(snippet: snippet)
                    .tag(snippet)
            }
        }
        .listStyle(.inset)
        .overlay {
            if snippets.isEmpty {
                ContentUnavailableView {
                    Text("snippets_empty_title")
                } description: {
                    Text("snippets_empty_subtitle")
                } actions: {
                    Button("new_snippet") {
                        showingNewSnippet = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    @ViewBuilder
    private var emptyDetailView: some View {
        Text("select_snippet")
            .font(.title)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func deleteSnippet(_ snippet: Snippet) {
        if selectedSnippet?.id == snippet.id {
            selectedSnippet = nil
        }
        modelContext.delete(snippet)
        do {
            try modelContext.save()
        } catch {
            Log.snippets.error("Failed to save after snippet delete: \(error)")
        }
    }
}

// MARK: - Snippet Row

struct SnippetRow: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var snippet: Snippet

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(snippet.trigger)
                    .font(.system(.body, design: .monospaced))
                    .fontWeight(.medium)
                    .foregroundStyle(snippet.isEnabled ? .primary : .secondary)

                Text(snippet.expansion)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer()

            Toggle("", isOn: $snippet.isEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .onChange(of: snippet.isEnabled) {
                    do {
                        try modelContext.save()
                    } catch {
                        Log.snippets.error("Failed to save snippet toggle: \(error)")
                    }
                }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Snippet Detail View

struct SnippetDetailView: View {
    let snippet: Snippet
    let onDelete: () -> Void

    @Query private var allSnippets: [Snippet]
    @State private var showingEditor = false
    @State private var showingDeleteConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(snippet.trigger)
                    .font(.system(.headline, design: .monospaced))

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
            .alert("delete_snippet", isPresented: $showingDeleteConfirmation) {
                Button("cancel", role: .cancel) { }
                Button("delete", role: .destructive) {
                    onDelete()
                }
            } message: {
                Text("delete_snippet_confirmation \(snippet.trigger)")
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("snippet_expansion")
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)

                        Text(snippet.expansion)
                            .font(.body)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.primary.opacity(0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .textSelection(.enabled)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("created")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(snippet.createdAt, style: .date)
                            .font(.caption)
                    }

                    if snippet.updatedAt != snippet.createdAt {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("updated")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(snippet.updatedAt, style: .date)
                                .font(.caption)
                        }
                    }
                }
                .padding()
            }
        }
        .sheet(isPresented: $showingEditor) {
            SnippetEditorSheet(
                snippet: snippet,
                existingTriggers: allSnippets.filter { $0.id != snippet.id }.map(\.trigger)
            ) { _ in }
        }
    }
}

#Preview {
    SnippetsView()
}
