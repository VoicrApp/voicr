import SwiftUI
import VoicrIntelligence

/// Settings → AI Engine: which engine rewrites text, and the way in to change it.
///
/// The row states the current engine and what it means for the user's text —
/// including "none", which is a supported configuration. Changing it opens
/// `AIEngineSheet`, because the three paths need real estate the row doesn't have.
struct AIEngineSettingsSection: View {
    @ObservedObject private var aiEngine = AIEngine.shared
    @ObservedObject private var aiSettings = AISettings.shared

    @State private var showSheet = false

    var body: some View {
        SettingsSection(title: String(localized: "settings_ai_engine")) {
            SettingsRow {
                HStack {
                    SettingsIcon(
                        icon: aiEngine.isConfigured ? "sparkles" : "sparkles.slash",
                        color: aiEngine.isConfigured ? .blue : .gray
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: aiEngine.activeEngineName ?? String(localized: "settings_ai_none"))
                            .font(.body)
                        Text(String(localized: statusHint))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button(String(localized: "settings_ai_change")) { showSheet = true }
                        .controlSize(.small)
                }
            }
        }
        .sheet(isPresented: $showSheet) {
            AIEngineSheet()
        }
    }

    /// Says what the current choice actually means for the user's text — the
    /// privacy answer differs per engine and shouldn't be blurred into one sentence.
    private var statusHint: String.LocalizationValue {
        guard aiEngine.isConfigured, let vendor = aiSettings.vendor else {
            return "settings_ai_none_hint"
        }
        switch vendor {
        case .appleIntelligence:
            return "settings_ai_apple_quality_hint"
        case .ollama:
            return "settings_ai_ollama_quality_hint"
        default:
            return "settings_ai_cloud_hint"
        }
    }
}
