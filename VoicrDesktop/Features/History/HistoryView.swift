import SwiftUI
import SwiftData

struct HistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Recording.createdAt, order: .reverse) private var recordings: [Recording]

    @State private var selectedRecordingID: UUID?
    @State private var searchText = ""

    private var selectedRecording: Recording? {
        guard let id = selectedRecordingID else { return nil }
        return recordings.first { $0.id == id }
    }

    private var filteredRecordings: [Recording] {
        FilterHelpers.filter(recordings, searchText: searchText, contentKeyPath: \.content)
    }

    private var groupedRecordings: [DateGroup: [Recording]] {
        FilterHelpers.group(filteredRecordings, dateKeyPath: \.createdAt)
    }

    var body: some View {
        HSplitView {
            // List
            listView
                .frame(minWidth: 250, maxWidth: 350)

            // Detail
            if let recording = selectedRecording {
                RecordingDetailView(recording: recording)
            } else {
                emptyDetailView
            }
        }
        .navigationTitle("history")
        .searchable(text: $searchText, prompt: "search_history")
    }

    @ViewBuilder
    private var listView: some View {
        List(selection: $selectedRecordingID) {
            ForEach(DateGroup.allCases, id: \.self) { group in
                if let recordings = groupedRecordings[group], !recordings.isEmpty {
                    Section(group.localizedName) {
                        ForEach(recordings, id: \.id) { recording in
                            RecordingRow(recording: recording)
                                .tag(recording.id)
                                .contextMenu {
                                    Button("copy") {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(recording.content, forType: .string)
                                    }
                                    Divider()
                                    Button("delete", role: .destructive) {
                                        deleteRecording(recording)
                                    }
                                }
                        }
                    }
                }
            }
        }
        .listStyle(.inset)
        .overlay {
            if recordings.isEmpty {
                ContentUnavailableView {
                    Text("no_recordings")
                }
            }
        }
    }

    @ViewBuilder
    private var emptyDetailView: some View {
        Text("select_recording")
            .font(.title)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func deleteRecording(_ recording: Recording) {
        if selectedRecordingID == recording.id {
            selectedRecordingID = nil
        }
        modelContext.delete(recording)
        do {
            try modelContext.save()
        } catch {
            Log.app.error("deleteRecording: failed to save - \(error)")
        }
    }
}

// MARK: - Recording Row

struct RecordingRow: View {
    let recording: Recording

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(recording.preview)
                .font(.body)
                .lineLimit(2)

            Text(recording.createdAt, style: .time)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Recording Detail View

struct RecordingDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var notes: [Note]
    let recording: Recording

    private var alreadySaved: Bool {
        let hash = Note.generateContentHash(recording.content)
        return notes.contains { $0.contentHash == hash }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading) {
                    Text(recording.createdAt, style: .date)
                        .font(.headline)
                    Text(recording.createdAt, style: .time)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Divider()

                // Content
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Spacer()

                        Button {
                            saveAsNote(content: recording.content, sourceRecordingId: recording.id)
                        } label: {
                            Label("note", systemImage: "note.text.badge.plus")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(alreadySaved)

                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(recording.content, forType: .string)
                        } label: {
                            Label("copy", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }

                    Text(recording.content)
                        .font(.body)
                        .textSelection(.enabled)
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.primary.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding()
        }
    }

    private func saveAsNote(content: String, sourceRecordingId: UUID) {
        let note = Note(content: content, sourceRecordingId: sourceRecordingId)
        modelContext.insert(note)
        do {
            try modelContext.save()
        } catch {
            Log.app.error("saveAsNote: failed to save - \(error)")
        }
    }
}

// MARK: - Date Grouping

enum DateGroup: Int, CaseIterable {
    case today
    case yesterday
    case lastWeek
    case lastMonth
    case older

    var localizedName: LocalizedStringKey {
        switch self {
        case .today: return "today"
        case .yesterday: return "yesterday"
        case .lastWeek: return "last_week"
        case .lastMonth: return "last_30_days"
        case .older: return "older"
        }
    }

    static func from(date: Date) -> DateGroup {
        let calendar = Calendar.current
        let now = Date()

        if calendar.isDateInToday(date) {
            return .today
        } else if calendar.isDateInYesterday(date) {
            return .yesterday
        } else if let weekAgo = calendar.date(byAdding: .day, value: -7, to: now),
                  date > weekAgo {
            return .lastWeek
        } else if let monthAgo = calendar.date(byAdding: .day, value: -30, to: now),
                  date > monthAgo {
            return .lastMonth
        } else {
            return .older
        }
    }
}

#Preview {
    HistoryView()
}
