import Foundation
import SwiftData

/// Validates SwiftData store integrity and provides backup/recovery.
@MainActor
enum StoreHealthCheck {

    /// Verifies that all model types can be fetched from the store.
    /// Returns true if the store is healthy, false if any fetch fails.
    static func verify(container: ModelContainer) -> Bool {
        let context = container.mainContext

        do {
            _ = try context.fetch(FetchDescriptor<Recording>())
            _ = try context.fetch(FetchDescriptor<Note>())
            _ = try context.fetch(FetchDescriptor<Rule>())
            _ = try context.fetch(FetchDescriptor<Correction>())
            _ = try context.fetch(FetchDescriptor<AppSettings>())
            Log.app.info("StoreHealthCheck: all model types OK")
            return true
        } catch {
            Log.app.error("StoreHealthCheck: store verification failed - \(error)")
            return false
        }
    }

    /// Backs up the SwiftData .store file to a timestamped copy in the same directory.
    /// SwiftData uses a SQLite file at the default application support path.
    static func backupStore() {
        let fm = FileManager.default

        guard let storeURL = defaultStoreURL() else {
            Log.app.warning("StoreHealthCheck: cannot locate store file for backup")
            return
        }

        guard fm.fileExists(atPath: storeURL.path) else {
            Log.app.warning("StoreHealthCheck: store file does not exist at \(storeURL.path)")
            return
        }

        let backupDir = storeURL.deletingLastPathComponent().appendingPathComponent("Backups")
        do {
            try fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
        } catch {
            Log.app.error("StoreHealthCheck: failed to create backup directory - \(error)")
            return
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HHmmss"
        let timestamp = formatter.string(from: Date())
        let backupURL = backupDir.appendingPathComponent("default_\(timestamp).store")

        do {
            try fm.copyItem(at: storeURL, to: backupURL)

            // Also backup WAL and SHM files if they exist
            let walURL = storeURL.appendingPathExtension("wal")
            if fm.fileExists(atPath: walURL.path) {
                try fm.copyItem(at: walURL, to: backupURL.appendingPathExtension("wal"))
            }
            let shmURL = storeURL.appendingPathExtension("shm")
            if fm.fileExists(atPath: shmURL.path) {
                try fm.copyItem(at: shmURL, to: backupURL.appendingPathExtension("shm"))
            }

            Log.app.info("StoreHealthCheck: backup created at \(backupURL.path)")

            // Keep only 5 most recent backups
            pruneBackups(in: backupDir)
        } catch {
            Log.app.error("StoreHealthCheck: backup failed - \(error)")
        }
    }

    /// Returns the SwiftData store URL used by the app (must match VoicrDesktopApp.sharedModelContainer).
    static func defaultStoreURL() -> URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return appSupport.appendingPathComponent("VoicrDesktop").appendingPathComponent("VoicrDesktop.sqlite")
    }

    /// Removes old backups, keeping only the 5 most recent.
    private static func pruneBackups(in directory: URL) {
        let fm = FileManager.default
        do {
            let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey])
                .filter { $0.pathExtension == "store" }
                .sorted { a, b in
                    let dateA = (try? a.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
                    let dateB = (try? b.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
                    return dateA > dateB
                }

            // Remove all but the 5 newest
            for file in files.dropFirst(5) {
                try? fm.removeItem(at: file)
                // Also remove associated WAL/SHM
                try? fm.removeItem(at: file.appendingPathExtension("wal"))
                try? fm.removeItem(at: file.appendingPathExtension("shm"))
            }
        } catch {
            Log.app.error("StoreHealthCheck: pruneBackups failed - \(error)")
        }
    }
}
