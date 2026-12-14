import Foundation
import AppKit

struct VersionInfo: Codable, Equatable {
    let versionNumber: Int
    let versionName: String
    let changelog: [String]
    let downloadURL: String
}

struct CachedUpdate: Codable {
    let data: VersionInfo?
    let lastCheckTime: Date
    let dismissedVersion: Int?
}

@MainActor
final class UpdateService: ObservableObject {
    static let shared = UpdateService()

    @Published var availableUpdate: VersionInfo?
    @Published var shouldShowModal = false

    private let checkInterval: TimeInterval = 24 * 60 * 60
    private let cacheKey = "cachedUpdate"

    private var currentVersionNumber: Int {
        Bundle.main.infoDictionary?["CURRENT_PROJECT_VERSION"] as? Int
            ?? Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0")
            ?? 0
    }

    /// False in Debug and source builds: no feed is configured (see `AppLinks.updateFeed`).
    var isEnabled: Bool { AppLinks.updateFeed != nil }

    private init() {
        loadCache()
    }

    /// Called when app gains focus. Checks at most once per day.
    func checkIfNeeded() {
        guard isEnabled else { return }
        if let cached = loadCachedUpdate(), -cached.lastCheckTime.timeIntervalSinceNow < checkInterval {
            if let data = cached.data, data.versionNumber > currentVersionNumber {
                availableUpdate = data
                shouldShowModal = cached.dismissedVersion != data.versionNumber
            }
            return
        }

        Task { await check() }
    }

    enum FreshCheckResult {
        case upToDate
        case updateAvailable(VersionInfo)
        case error
    }

    /// Background check — also shows modal for non-dismissed versions.
    func check() async {
        let result = await fetchRemote()
        if case .updateAvailable(let info) = result {
            let dismissed = loadCachedUpdate()?.dismissedVersion
            shouldShowModal = dismissed != info.versionNumber
        }
    }

    /// Always fetches fresh version info, updates cache + global store, returns result.
    func freshCheck() async -> FreshCheckResult {
        return await fetchRemote()
    }

    private func fetchRemote() async -> FreshCheckResult {
        guard let url = AppLinks.updateFeed else { return .error }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let remote = try JSONDecoder().decode(VersionInfo.self, from: data)

            let dismissed = loadCachedUpdate()?.dismissedVersion
            let hasUpdate = remote.versionNumber > currentVersionNumber

            availableUpdate = hasUpdate ? remote : nil

            saveCache(CachedUpdate(
                data: hasUpdate ? remote : nil,
                lastCheckTime: Date(),
                dismissedVersion: dismissed
            ))

            Log.app.info("Update check: remote v\(remote.versionNumber), current v\(self.currentVersionNumber)")
            return hasUpdate ? .updateAvailable(remote) : .upToDate
        } catch {
            Log.app.error("Update check failed: \(error)")
            return .error
        }
    }

    func dismissUpdate() {
        guard let update = availableUpdate else { return }
        shouldShowModal = false

        if var cached = loadCachedUpdate() {
            cached = CachedUpdate(
                data: cached.data,
                lastCheckTime: cached.lastCheckTime,
                dismissedVersion: update.versionNumber
            )
            saveCache(cached)
        }
    }

    func openDownloadPage() {
        guard let update = availableUpdate, let url = URL(string: update.downloadURL) else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Cache

    private func loadCache() {
        // A source build shares the official app's bundle ID and so its
        // UserDefaults; don't surface an update the official app cached.
        guard isEnabled, let cached = loadCachedUpdate() else { return }
        if let data = cached.data, data.versionNumber > currentVersionNumber {
            availableUpdate = data
        }
    }

    private func loadCachedUpdate() -> CachedUpdate? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey) else { return nil }
        return try? JSONDecoder().decode(CachedUpdate.self, from: data)
    }

    private func saveCache(_ cached: CachedUpdate) {
        if let data = try? JSONEncoder().encode(cached) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }
}
