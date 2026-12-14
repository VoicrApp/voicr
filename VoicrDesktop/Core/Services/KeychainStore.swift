import Foundation
import Security

/// Minimal generic-password Keychain wrapper. Provider API keys and secrets live
/// here — never in `UserDefaults`.
///
/// Items go to the user's login keychain (the file-based keychain), not the
/// data protection keychain. The data protection keychain needs a
/// keychain-access-group entitlement, which a Developer ID app only gets with a
/// provisioning profile. Voicr has neither, so every write there failed with
/// `errSecMissingEntitlement` (-34018) and cloud API keys were never saved. The
/// login keychain needs no entitlement. Its access list is bound to the app's
/// designated requirement (Team ID + bundle ID), so releases signed with the
/// same Developer ID keep access across updates, and it never syncs to iCloud.
/// Ad-hoc signed debug builds may get a one-time "allow access" prompt after a
/// rebuild.
enum KeychainStore {
    /// Bundle-scoped service name for every Voicr Keychain item.
    private static let service = "pro.voicr.desktop.credentials"

    /// Stores `value` under `account`, or removes the item when `value` is nil or
    /// empty. Returns `true` on success; failures are logged with their
    /// `OSStatus` so a broken store can never again fail silently.
    @discardableResult
    static func set(_ value: String?, for account: String) -> Bool {
        let query = baseQuery(account: account)

        // Trim before storing — a pasted API key almost always carries a trailing
        // newline or space, which would corrupt the `Authorization` header
        // (Foundation drops/mangles CR/LF) and surface as a misleading 401.
        // Whitespace-only means "clear".
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else {
            let status = SecItemDelete(query as CFDictionary)
            return check(status == errSecSuccess || status == errSecItemNotFound,
                         status, "delete", account)
        }

        let data = Data(trimmed.utf8)
        let existing = SecItemCopyMatching(query as CFDictionary, nil)
        if existing == errSecSuccess {
            let update: [String: Any] = [kSecValueData as String: data]
            let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
            return check(status == errSecSuccess, status, "update", account)
        } else {
            var insert = query
            insert[kSecValueData as String] = data
            let status = SecItemAdd(insert as CFDictionary, nil)
            return check(status == errSecSuccess, status, "add", account)
        }
    }

    static func value(for account: String) -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            if status != errSecItemNotFound {
                Log.settings.error("Keychain read failed for \(account, privacy: .public): \(status)")
            }
            return nil
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// Removes every credential for a vendor — used when the user clears a
    /// provider's configuration.
    static func clearAll(accounts: [String]) {
        for account in accounts {
            set(nil, for: account)
        }
    }

    // MARK: - Private

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    /// Logs a failed operation (account name and status only, never the value)
    /// and passes the result through.
    private static func check(_ ok: Bool, _ status: OSStatus, _ operation: String, _ account: String) -> Bool {
        if !ok {
            Log.settings.error("Keychain \(operation, privacy: .public) failed for \(account, privacy: .public): \(status)")
        }
        return ok
    }
}
