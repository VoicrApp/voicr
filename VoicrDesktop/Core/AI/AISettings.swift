import Foundation
import Combine
import VoicrIntelligence

/// Stored AI-engine configuration: which vendor is selected, its non-secret
/// fields, and (via the Keychain) its secrets.
///
/// Split by sensitivity, deliberately:
/// - **Keychain** — anything secret (API keys, AWS secrets), one item per
///   vendor+field so switching vendors doesn't clobber the previous one's key.
/// - **UserDefaults** — the selected vendor and non-secret fields (model ids,
///   endpoints, regions). Not secrets, and needed to render Settings before any
///   Keychain prompt.
@MainActor
final class AISettings: ObservableObject {
    static let shared = AISettings()

    private enum Keys {
        static let vendor = "voicr.ai.vendor"
        /// Non-secret field values, as `<vendor>.<field>`.
        static func field(_ vendor: LLMVendor, _ fieldID: String) -> String {
            "voicr.ai.field.\(vendor.rawValue).\(fieldID)"
        }
        /// Keychain account for a secret field.
        static func secret(_ vendor: LLMVendor, _ fieldID: String) -> String {
            "ai.\(vendor.rawValue).\(fieldID)"
        }
    }

    private let defaults: UserDefaults

    /// The selected engine, or `nil` when the user skipped AI setup.
    ///
    /// A vendor whose macOS requirement isn't met resolves to `nil` rather than
    /// being honored — e.g. Apple Intelligence selected, then the settings moved to
    /// a Mac on macOS 15.
    @Published var vendor: LLMVendor? {
        didSet {
            guard oldValue != vendor else { return }
            if let vendor {
                defaults.set(vendor.rawValue, forKey: Keys.vendor)
            } else {
                defaults.removeObject(forKey: Keys.vendor)
            }
            AIEngine.shared.refresh()
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let raw = defaults.string(forKey: Keys.vendor) ?? ""
        let stored = LLMVendor(rawValue: raw)
        let resolved = (stored?.isSupportedOnThisMac ?? false) ? stored : nil
        // Seed the backing storage rather than assigning `self.vendor`.
        //
        // `@Published var vendor` gets an implicit `nil` initial value, so an
        // assignment here runs the full setter — including `didSet`, which reaches
        // for `AIEngine.shared`. When AIEngine is the one that started this (its
        // own init calls `refresh()`, which touches `AISettings.shared`), that
        // re-enters AIEngine's still-running `dispatch_once` and traps with
        // "trying to lock recursively". Seeding the storage skips `didSet`, which
        // is also correct on its own terms: nothing changed, so there is nothing
        // to persist or propagate.
        _vendor = Published(initialValue: resolved)
    }

    // MARK: - Field access

    /// Reads one field's value — Keychain for secrets, `UserDefaults` otherwise.
    func value(for field: LLMField, vendor: LLMVendor) -> String {
        if field.isSecret {
            return KeychainStore.value(for: Keys.secret(vendor, field.id)) ?? ""
        }
        return defaults.string(forKey: Keys.field(vendor, field.id)) ?? ""
    }

    func setValue(_ value: String, for field: LLMField, vendor: LLMVendor) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if field.isSecret {
            KeychainStore.set(trimmed, for: Keys.secret(vendor, field.id))
        } else if trimmed.isEmpty {
            defaults.removeObject(forKey: Keys.field(vendor, field.id))
        } else {
            defaults.set(trimmed, forKey: Keys.field(vendor, field.id))
        }
        AIEngine.shared.refresh()
    }

    /// Every field value for a vendor, in the shape `LLMVendor.provider` expects.
    func fieldValues(for vendor: LLMVendor) -> [String: String] {
        var values: [String: String] = [:]
        for field in vendor.fields {
            values[field.id] = value(for: field, vendor: vendor)
        }
        // Ollama's model isn't declared as a field (its pane renders a picker of
        // installed models), but resolution still expects it under "model".
        if vendor == .ollama {
            values["model"] = ollamaModel
        }
        return values
    }

    /// The single API key branded vendors take, read from the Keychain.
    func apiKey(for vendor: LLMVendor) -> String {
        KeychainStore.value(for: Keys.secret(vendor, "apiKey")) ?? ""
    }

    func setAPIKey(_ key: String, for vendor: LLMVendor) {
        KeychainStore.set(key, for: Keys.secret(vendor, "apiKey"))
        AIEngine.shared.refresh()
    }

    /// Whether a vendor has everything it needs to resolve. Used to mark
    /// configured vendors in the picker.
    func isConfigured(_ vendor: LLMVendor) -> Bool {
        vendor.provider(
            apiKey: apiKey(for: vendor),
            fieldValues: fieldValues(for: vendor)
        ) != nil
    }

    // MARK: - Ollama

    /// The Ollama model the user picked from their installed models. Not a secret.
    @Published var ollamaModel: String = UserDefaults.standard.string(forKey: "voicr.ai.ollamaModel") ?? "" {
        didSet {
            guard oldValue != ollamaModel else { return }
            if ollamaModel.isEmpty {
                defaults.removeObject(forKey: "voicr.ai.ollamaModel")
            } else {
                defaults.set(ollamaModel, forKey: "voicr.ai.ollamaModel")
            }
            AIEngine.shared.refresh()
        }
    }

    // MARK: - Clearing

    /// Forgets a vendor's configuration entirely, including its secrets.
    func clear(_ vendor: LLMVendor) {
        for field in vendor.fields {
            if field.isSecret {
                KeychainStore.set(nil, for: Keys.secret(vendor, field.id))
            } else {
                defaults.removeObject(forKey: Keys.field(vendor, field.id))
            }
        }
        // Branded vendors keep their key under "apiKey" even when `fields` is empty.
        KeychainStore.set(nil, for: Keys.secret(vendor, "apiKey"))
        if vendor == .ollama { ollamaModel = "" }
        if self.vendor == vendor { self.vendor = nil }
        AIEngine.shared.refresh()
    }
}
