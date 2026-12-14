import Foundation

/// The only web addresses Voicr 3.0 knows about.
///
/// There is no account, no login and no billing page — 3.0 is free and has no
/// backend. `updateFeed` points at a static JSON file (the update check); the
/// rest are informational pages the user opens in a browser.
enum AppLinks {
    #if DEBUG
        static let website = "http://localhost:3000/"
        static let privacy = "http://localhost:3000/privacy/"
        static let terms = "http://localhost:3000/terms/"
    #else
        static let website = "https://voicr.pro/"
        static let privacy = "https://voicr.pro/privacy/"
        static let terms = "https://voicr.pro/terms/"
    #endif

    static let sourceCode = "https://github.com/VoicrApp/voicr"
    static let newIssue = "https://github.com/VoicrApp/voicr/issues/new/choose"

    /// Info.plist key that carries the `VOICR_UPDATE_FEED_URL` build setting.
    static let updateFeedInfoKey = "VoicrUpdateFeedURL"

    /// The update feed, or `nil` when this build doesn't check for updates.
    ///
    /// Only official release builds set `VOICR_UPDATE_FEED_URL`. Debug builds,
    /// source builds and forks leave it empty, so they never poll voicr.pro and
    /// never tell their users to download the official DMG.
    static var updateFeed: URL? {
        updateFeedURL(from: Bundle.main.infoDictionary)
    }

    static func updateFeedURL(from info: [String: Any]?) -> URL? {
        guard let raw = info?[updateFeedInfoKey] as? String else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // An unexpanded "$(VOICR_UPDATE_FEED_URL)" means the setting was never defined.
        guard !value.isEmpty, !value.hasPrefix("$("),
              let url = URL(string: value),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host?.isEmpty == false
        else { return nil }
        return url
    }
}
