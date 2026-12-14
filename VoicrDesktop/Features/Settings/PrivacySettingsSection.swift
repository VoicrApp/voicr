import SwiftUI
import VoicrIntelligence
import VoicrTranscription

/// Settings → Privacy: what leaves this Mac, for the configuration that's actually
/// in effect right now.
///
/// Not a policy statement — a readout. Voicr 3.0's whole pitch is that dictation
/// can stay on the device, and a claim like that is only worth anything if the app
/// will also say plainly when it *isn't* true. So the AI row names the provider
/// when text is being sent to one, and the summary only claims "nothing leaves"
/// when nothing does.
struct PrivacySettingsSection: View {
    @ObservedObject private var aiEngine = AIEngine.shared
    @ObservedObject private var engineSettings = EngineSettings.shared

    var body: some View {
        SettingsSection(title: String(localized: "settings_privacy")) {
            VStack(spacing: 0) {
                summaryRow

                Divider().padding(.leading, 44)
                row(
                    icon: "waveform",
                    color: .blue,
                    title: String(localized: "privacy_audio"),
                    detail: String(localized: "privacy_audio_detail")
                )

                Divider().padding(.leading, 44)
                row(
                    icon: aiEngine.sendsTextOffDevice ? "arrow.up.right.circle" : "sparkles",
                    color: aiEngine.sendsTextOffDevice ? .orange : .indigo,
                    title: String(localized: "privacy_text"),
                    detail: textDetail
                )

                if engineSettings.engine == .whisperKit {
                    Divider().padding(.leading, 44)
                    row(
                        icon: "arrow.down.circle",
                        color: .teal,
                        title: String(localized: "privacy_models"),
                        detail: String(localized: "privacy_models_detail")
                    )
                }

                // Only official builds check for updates (see AppLinks.updateFeed).
                if UpdateService.shared.isEnabled {
                    Divider().padding(.leading, 44)
                    row(
                        icon: "arrow.triangle.2.circlepath",
                        color: .gray,
                        title: String(localized: "privacy_updates"),
                        detail: String(localized: "privacy_updates_detail")
                    )
                }
            }
        }
    }

    /// The headline answer. Only says "nothing leaves your Mac" when the configured
    /// AI engine is local — an update check is a version number, not the user's words.
    private var summaryRow: some View {
        SettingsRow {
            HStack {
                SettingsIcon(
                    icon: aiEngine.sendsTextOffDevice ? "lock.open" : "lock.fill",
                    color: aiEngine.sendsTextOffDevice ? .orange : .green
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: aiEngine.sendsTextOffDevice
                                ? "privacy_summary_cloud"
                                : "privacy_summary_local"))
                        .font(.body)
                        .fontWeight(.medium)
                    Text(String(localized: "privacy_summary_detail"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
        }
    }

    /// Names the provider rather than saying "a cloud provider" — the user chose a
    /// specific company, and that's who has their dictation.
    private var textDetail: String {
        guard aiEngine.isConfigured else {
            return String(localized: "privacy_text_no_engine")
        }
        guard aiEngine.sendsTextOffDevice else {
            return String(localized: "privacy_text_local")
        }
        return String(localized: "privacy_text_cloud \(aiEngine.activeEngineName ?? "")")
    }

    private func row(icon: String, color: Color, title: String, detail: String) -> some View {
        SettingsRow {
            HStack(alignment: .top) {
                SettingsIcon(icon: icon, color: color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.body)
                    Text(verbatim: detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
        }
    }
}
