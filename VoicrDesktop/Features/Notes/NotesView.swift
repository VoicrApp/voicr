import SwiftUI
import SwiftData

struct NotesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Note.createdAt, order: .reverse) private var notes: [Note]

    @State private var selectedNoteID: UUID?
    @State private var searchText = ""

    private var selectedNote: Note? {
        guard let id = selectedNoteID else { return nil }
        return notes.first { $0.id == id }
    }

    private var filteredNotes: [Note] {
        FilterHelpers.filter(notes, searchText: searchText, contentKeyPath: \.content)
    }

    private var groupedNotes: [DateGroup: [Note]] {
        FilterHelpers.group(filteredNotes, dateKeyPath: \.createdAt)
    }

    var body: some View {
        HSplitView {
            // List
            listView
                .frame(minWidth: 250, maxWidth: 350)

            // Detail
            if let note = selectedNote {
                NoteDetailView(note: note) {
                    deleteNote(note)
                }
            } else {
                emptyDetailView
            }
        }
        .navigationTitle("notes")
        .searchable(text: $searchText, prompt: "search_notes")
    }

    @ViewBuilder
    private var listView: some View {
        List(selection: $selectedNoteID) {
            ForEach(DateGroup.allCases, id: \.self) { group in
                if let notes = groupedNotes[group], !notes.isEmpty {
                    Section(group.localizedName) {
                        ForEach(notes, id: \.id) { note in
                            NoteRow(note: note)
                                .tag(note.id)
                                .contextMenu {
                                    Button("copy") {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(note.content, forType: .string)
                                    }
                                    Divider()
                                    Button("delete", role: .destructive) {
                                        deleteNote(note)
                                    }
                                }
                        }
                    }
                }
            }
        }
        .listStyle(.inset)
        .overlay {
            if notes.isEmpty {
                ContentUnavailableView {
                    Text("no_notes")
                }
            }
        }
    }

    @ViewBuilder
    private var emptyDetailView: some View {
        Text("select_note")
            .font(.title)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func deleteNote(_ note: Note) {
        if selectedNoteID == note.id {
            selectedNoteID = nil
        }
        modelContext.delete(note)
        do {
            try modelContext.save()
        } catch {
            Log.app.error("deleteNote: failed to save - \(error)")
        }
    }
}

// MARK: - Note Row

struct NoteRow: View {
    let note: Note

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(note.preview)
                .font(.body)
                .lineLimit(2)

            Text(note.createdAt, style: .time)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Note Detail View

struct NoteDetailView: View {
    let note: Note
    let onDelete: () -> Void

    @State private var showingDeleteConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading) {
                    Text(note.createdAt, style: .date)
                        .font(.headline)
                    Text(note.createdAt, style: .time)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(note.content, forType: .string)
                    } label: {
                        Label("copy", systemImage: "doc.on.doc")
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
            .alert("delete_note", isPresented: $showingDeleteConfirmation) {
                Button("cancel", role: .cancel) { }
                Button("delete", role: .destructive) {
                    onDelete()
                }
            } message: {
                Text("delete_note_confirmation")
            }

            Divider()

            // Content
            ScrollView {
                Text(note.content)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
        }
    }
}

#Preview {
    NotesView()
}
