import AppKit

/// Whether Voicr shows an icon in the Dock. The menu bar icon is always there.
///
/// Stored in UserDefaults rather than `AppSettings`: it has to be applied in
/// `applicationWillFinishLaunching`, before SwiftData is available, or a hidden
/// icon would flash in the Dock on every launch.
enum DockIconPreference {
    static let defaultsKey = "voicr.app.showInDock"

    /// Shown unless the user turned it off.
    static func isShown(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: defaultsKey) as? Bool ?? true
    }

    static func store(_ shown: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(shown, forKey: defaultsKey)
    }

    /// `.accessory` apps have no Dock icon and don't appear in Command-Tab;
    /// their windows still open from the menu bar icon.
    static func activationPolicy(showInDock: Bool) -> NSApplication.ActivationPolicy {
        showInDock ? .regular : .accessory
    }
}
