import SwiftUI

/// Settings → About → Open-source licenses.
///
/// Shows `THIRD_PARTY_NOTICES.md`, which the build copies into the app bundle.
/// MIT and Apache-2.0 require those notices to ship with the binary, so this
/// is a license obligation, not decoration.
struct AcknowledgementsSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let notices = AcknowledgementsSheet.loadNotices()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("open_source_licenses")
                    .font(.headline)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text("open_source_licenses_intro")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Link(destination: URL(string: AppLinks.sourceCode)!) {
                Label(String(localized: "source_code"), systemImage: "arrow.up.right")
                    .font(.callout)
            }

            ScrollView {
                Text(notices ?? AppLinks.sourceCode + "/blob/master/THIRD_PARTY_NOTICES.md")
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .textBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
            )

            HStack {
                Spacer()
                Button(String(localized: "close")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 520)
    }

    static func loadNotices(in bundle: Bundle = .main) -> String? {
        guard let url = bundle.url(forResource: "THIRD_PARTY_NOTICES", withExtension: "md") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}

#Preview {
    AcknowledgementsSheet()
}
