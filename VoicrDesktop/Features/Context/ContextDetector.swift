import AppKit

/// Detects the current application context for rule matching
class ContextDetector {

    func detectContext() -> AppContext {
        let frontmostApp = NSWorkspace.shared.frontmostApplication
        return AppContext(
            bundleIdentifier: frontmostApp?.bundleIdentifier,
            appName: frontmostApp?.localizedName
        )
    }
}
