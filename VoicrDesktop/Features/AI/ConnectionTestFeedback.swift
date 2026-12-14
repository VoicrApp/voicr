import SwiftUI
import VoicrIntelligence

/// One place that turns a `ConnectionTest` into user-facing text, so onboarding and
/// Settings can't describe the same outcome differently.
enum ConnectionTestCopy {
    static func message(for result: ConnectionTest) -> String {
        switch result {
        case .ok:
            String(localized: "ai_test_ok")
        case .invalidCredentials:
            String(localized: "ai_invalid_credentials")
        case .modelUnavailable:
            String(localized: "ai_model_unavailable")
        case .rateLimited:
            String(localized: "ai_rate_limited")
        case .insufficientCredit:
            String(localized: "ai_insufficient_credit")
        case .network(let message), .providerError(let message):
            message
        }
    }
}

/// Inline outcome beside a Test button: a dot and a word, not a paragraph.
///
/// Shared by every pane. A pane that runs a test but never shows its result leaves
/// the user staring at a button that did nothing — which is exactly what the Ollama
/// pane did before this existed.
struct ConnectionTestPill: View {
    let result: ConnectionTest

    var body: some View {
        let isOK = result == .ok
        HStack(spacing: 6) {
            Circle()
                .fill(isOK ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
            Text(verbatim: ConnectionTestCopy.message(for: result))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isOK ? Color.green : .secondary)
                .lineLimit(2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill((isOK ? Color.green : Color.orange).opacity(0.12)))
    }
}
