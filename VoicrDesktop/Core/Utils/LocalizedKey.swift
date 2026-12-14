import Foundation

extension String {
    /// Looks up a localization key that isn't a compile-time literal — an enum's
    /// `titleKey`, a key passed into a reusable view, a vendor identifier.
    ///
    /// `String(localized:)` takes a `LocalizationValue`, which the string catalog
    /// extracts at build time; that only works for literals. This goes through the
    /// bundle instead, so a key computed at runtime still resolves. Keys still have
    /// to exist in `translations/*.json` — they're generated into the catalog by
    /// `scripts/generate_xcstrings.py`, not discovered from source.
    ///
    /// Falls back to the key itself, which makes a missing key obvious in the UI
    /// rather than silently blank.
    init(localizedKey key: String) {
        self = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    }
}
