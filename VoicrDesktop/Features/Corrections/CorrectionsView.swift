import SwiftUI
import SwiftData

struct CorrectionsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Correction.name) private var corrections: [Correction]

    @ObservedObject private var aiEngine = AIEngine.shared

    @State private var selectedCorrection: Correction?
    @State private var showingNewCorrection = false

    var body: some View {
        VStack(spacing: 0) {
            // Corrections are pure AI work — Option+Space already says this when
            // pressed, but the tab shouldn't look functional while it isn't.
            if !aiEngine.isConfigured {
                AINotConfiguredBanner(
                    title: String(localized: "corrections_needs_ai"),
                    message: String(localized: "corrections_needs_ai_description"),
                    style: .bar
                )
            }

            HSplitView {
                // List
                listView
                    .frame(minWidth: 250, maxWidth: 350)

                // Detail
                if let correction = selectedCorrection {
                    CorrectionDetailView(correction: correction) {
                        deleteCorrection(correction)
                    }
                } else {
                    emptyDetailView
                }
            }
        }
        .navigationTitle("corrections")
        .toolbarBackground(aiEngine.isConfigured ? .automatic : .hidden, for: .windowToolbar)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingNewCorrection = true
                } label: {
                    Label("create_correction", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingNewCorrection) {
            CorrectionEditorSheet(correction: nil) { newCorrection in
                modelContext.insert(newCorrection)
                do {
                    try modelContext.save()
                } catch {
                    Log.correction.error("Failed to save new correction: \(error)")
                }
                selectedCorrection = newCorrection
            }
        }
    }

    @ViewBuilder
    private var listView: some View {
        List(selection: $selectedCorrection) {
            ForEach(corrections) { correction in
                CorrectionRow(correction: correction)
                    .tag(correction)
            }
        }
        .listStyle(.inset)
        .overlay {
            if corrections.isEmpty {
                ContentUnavailableView {
                    Text("no_corrections")
                } description: {
                    Text("no_corrections_description")
                } actions: {
                    Button("create_correction") {
                        showingNewCorrection = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    @ViewBuilder
    private var emptyDetailView: some View {
        Text("select_correction")
            .font(.title)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func deleteCorrection(_ correction: Correction) {
        if selectedCorrection?.id == correction.id {
            selectedCorrection = nil
        }
        modelContext.delete(correction)
        do {
            try modelContext.save()
        } catch {
            Log.correction.error("Failed to save after correction delete: \(error)")
        }
    }
}

// MARK: - Correction Row

struct CorrectionRow: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var correction: Correction

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(correction.name)
                    .fontWeight(.medium)
                    .foregroundStyle(correction.isEnabled ? .primary : .secondary)

                Text(correction.prompt)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer()

            Toggle("", isOn: $correction.isEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .onChange(of: correction.isEnabled) {
                    do {
                        try modelContext.save()
                    } catch {
                        Log.correction.error("Failed to save correction toggle: \(error)")
                    }
                }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Correction Detail View

struct CorrectionDetailView: View {
    let correction: Correction
    let onDelete: () -> Void

    @State private var showingEditor = false
    @State private var showingDeleteConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text(correction.name)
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
            .alert("delete_correction", isPresented: $showingDeleteConfirmation) {
                Button("cancel", role: .cancel) { }
                Button("delete", role: .destructive) {
                    onDelete()
                }
            } message: {
                Text("delete_correction_confirmation \(correction.name)")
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

                        Text(correction.prompt)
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
                        Text(correction.createdAt, style: .date)
                            .font(.caption)
                    }

                    if correction.updatedAt != correction.createdAt {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("updated")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(correction.updatedAt, style: .date)
                                .font(.caption)
                        }
                    }
                }
                .padding()
            }
        }
        .sheet(isPresented: $showingEditor) {
            CorrectionEditorSheet(correction: correction) { _ in }
        }
    }
}

// MARK: - Correction Editor Sheet

struct CorrectionEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let correction: Correction?
    let onCreate: (Correction) -> Void

    @State private var name = ""
    @State private var prompt = ""

    private var isEditing: Bool { correction != nil }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("cancel") {
                    dismiss()
                }
                .keyboardShortcut(.escape, modifiers: [])

                Spacer()

                Text(isEditing ? "edit_correction" : "new_correction")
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
                    // Name section
                    nameSection

                    // Prompt section
                    promptSection
                }
                .padding(24)
            }
        }
        .frame(width: 520, height: 400)
        .onAppear {
            if let correction = correction {
                name = correction.name
                prompt = correction.prompt
            }
        }
    }

    // MARK: - Name Section

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("correction_name")
                .font(.subheadline)
                .fontWeight(.medium)

            TextField("correction_name_placeholder", text: $name)
                .textFieldStyle(.roundedBorder)
        }
    }

    // MARK: - Prompt Section

    private var promptSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("correction_prompt")
                .font(.subheadline)
                .fontWeight(.medium)

            TextEditor(text: $prompt)
                .font(.body)
                .frame(height: 120)
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                )
                .overlay(alignment: .topLeading) {
                    if prompt.isEmpty {
                        Text("correction_prompt_placeholder")
                            .font(.body)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }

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
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !prompt.trimmingCharacters(in: .whitespaces).isEmpty
            && prompt.count <= 500
    }

    // MARK: - Save

    private func save() {
        if let correction = correction {
            correction.name = name.trimmingCharacters(in: .whitespaces)
            correction.prompt = prompt.trimmingCharacters(in: .whitespaces)
            correction.updatedAt = Date()
            do {
                try modelContext.save()
            } catch {
                Log.correction.error("Failed to save correction edit: \(error)")
            }
        } else {
            let newCorrection = Correction(
                name: name.trimmingCharacters(in: .whitespaces),
                prompt: prompt.trimmingCharacters(in: .whitespaces)
            )
            onCreate(newCorrection)
        }
    }
}

#Preview {
    CorrectionsView()
}
