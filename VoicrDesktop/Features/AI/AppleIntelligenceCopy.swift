import AppKit
import Foundation
import VoicrIntelligence

/// User-facing copy for Apple Intelligence's availability states.
///
/// Each reason has its own fix — a newer macOS, a different Mac, a System Settings
/// toggle, or simply waiting for the assets — so they get their own sentences
/// rather than one generic "unavailable".
///
/// Copy only: the On-Device path has nothing to configure, so the AI step activates
/// it directly and shows the reason on the card when it can't.
enum AppleIntelligenceCopy {
    /// Short title for the explanation dialog.
    static func title(for reason: AppleIntelligenceAdapter.Unavailability) -> String {
        switch reason {
        case .needsMacOS26: String(localized: "ai_ondevice_title_needs_os")
        case .deviceNotEligible: String(localized: "ai_ondevice_title_ineligible")
        case .notEnabled: String(localized: "ai_ondevice_title_not_enabled")
        case .modelNotReady: String(localized: "ai_ondevice_title_model_not_ready")
        case .other: String(localized: "ai_ondevice_title_unavailable")
        }
    }

    /// Whether opening System Settings can actually resolve this. An ineligible Mac
    /// or an old macOS has nothing to toggle, so offering the button would be a
    /// dead end.
    static func isFixableInSettings(_ reason: AppleIntelligenceAdapter.Unavailability) -> Bool {
        reason == .notEnabled
    }

    /// Opens the Apple Intelligence pane, falling back to System Settings itself if
    /// that pane identifier doesn't resolve on this macOS.
    static func openSettings() {
        let paneURL = URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension")
        if let paneURL, NSWorkspace.shared.open(paneURL) { return }
        if let root = URL(string: "x-apple.systempreferences:") {
            NSWorkspace.shared.open(root)
        }
    }

    static func message(for reason: AppleIntelligenceAdapter.Unavailability) -> String {
        switch reason {
        case .needsMacOS26: String(localized: "ai_ondevice_needs_os")
        case .deviceNotEligible: String(localized: "ai_ondevice_device_ineligible")
        case .notEnabled: String(localized: "ai_ondevice_not_enabled")
        case .modelNotReady: String(localized: "ai_ondevice_model_not_ready")
        case .other(let detail): detail
        }
    }
}
