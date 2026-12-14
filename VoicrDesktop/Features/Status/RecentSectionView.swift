import SwiftUI

struct RecentSectionView: View {
    let recordings: [Recording]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(String(localized: "recent_activity"), systemImage: "clock")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                ForEach(recordings) { recording in
                    HStack(spacing: 12) {
                        Text(recording.preview)
                            .font(.system(size: 13))
                            .lineLimit(1)
                            .foregroundStyle(.primary)

                        Spacer()

                        Text(recording.createdAt, style: .relative)
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)

                    if recording.id != recordings.last?.id {
                        Divider()
                            .padding(.leading, 14)
                    }
                }
            }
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
