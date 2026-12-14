import SwiftUI

/// "This needs an AI engine" — the one way the app says a feature is off because
/// no engine is set up.
///
/// Every AI-dependent surface uses this so they can't describe the same state
/// differently, and each carries a fix rather than a dead end: Set Up opens the
/// engine sheet right there, instead of sending the user to find Settings.
struct AINotConfiguredBanner: View {
    /// Localized already — callers pass their own wording, since "what you lose"
    /// differs per feature and a generic sentence would be useless.
    let title: String
    let message: String
    var style: Style = .inset

    @State private var showSheet = false

    enum Style {
        /// Edge-to-edge strip across the top of a pane (Rules, Corrections).
        case bar
        /// Rounded block inside a `SettingsSection`.
        case inset
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "sparkles.slash")
                .font(.system(size: 14))
                .foregroundStyle(.orange)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.body)
                    .fontWeight(.medium)
                Text(verbatim: message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button(String(localized: "settings_ai_setup")) { showSheet = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, style == .bar ? 16 : 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background)
        .overlay(alignment: .bottom) {
            if style == .bar {
                Rectangle()
                    .fill(Color(nsColor: .separatorColor))
                    .frame(height: 1)
            }
        }
        .sheet(isPresented: $showSheet) {
            AIEngineSheet()
        }
    }

    @ViewBuilder
    private var background: some View {
        switch style {
        case .bar:
            Color.orange.opacity(0.10)
        case .inset:
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.orange.opacity(0.10))
        }
    }
}
