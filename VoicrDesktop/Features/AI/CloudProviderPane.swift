import SwiftUI
import VoicrIntelligence

/// The Cloud configure layout: pick a provider, paste credentials, test, use.
///
/// Fields are rendered from each vendor's own `fields` declaration, so adding a
/// provider in `VoicrIntelligence` needs no UI change here. Secrets go to the
/// Keychain, everything else to `UserDefaults` — `AISettings` decides which.
struct CloudProviderPane: View {
    @Binding var vendor: LLMVendor
    @Binding var testResult: ConnectionTest?
    @Binding var isTesting: Bool
    /// Told which vendor's fields the user changed. A field saves as it's typed,
    /// but the engine switches only on a passing test, so a host that can be
    /// closed needs to know a new key may be sitting there unused.
    var onEdit: (LLMVendor) -> Void = { _ in }

    @ObservedObject private var aiSettings = AISettings.shared
    @ObservedObject private var aiEngine = AIEngine.shared

    /// Field values are held locally while editing and written on change, so a
    /// Keychain read isn't in the typing path.
    @State private var values: [String: String] = [:]

    private var isActive: Bool {
        aiSettings.vendor == vendor && aiEngine.isConfigured
    }

    private var canTest: Bool {
        vendor.provider(apiKey: values["apiKey"] ?? "", fieldValues: values) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingFieldLabel(text: String(localized: "ai_cloud_provider_label"))

            Color.clear.frame(height: 8)

            Picker("", selection: $vendor) {
                ForEach(LLMVendor.cloudVendors) { candidate in
                    Text(verbatim: label(for: candidate)).tag(candidate)
                }
            }
            .labelsHidden()
            .controlSize(.large)
            // Leading, not stretched: a menu Picker keeps its intrinsic width and
            // draws centred inside whatever frame it's given, so `maxWidth: .infinity`
            // parked it in the middle of the window. The design shows a full-width
            // dropdown; a natural-width popup button is the macOS norm and is what
            // the system control actually gives us.
            .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear.frame(height: 10)

            HStack(spacing: 8) {
                Text(vendor.taglineKey)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                if let model = vendor.brandedModel {
                    Text(verbatim: model)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }

            ForEach(vendor.fields) { field in
                Color.clear.frame(height: 18)
                fieldRow(field)
            }

            Color.clear.frame(height: 20)

            HStack(spacing: 12) {
                if isActive {
                    Label(String(localized: "ai_in_use"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.green)
                    Button(String(localized: "ai_test_again"), action: activate)
                        .controlSize(.large)
                        .disabled(!canTest || isTesting)
                } else {
                    Button(String(localized: "ai_test_and_use"), action: activate)
                        .controlSize(.large)
                        .buttonStyle(.borderedProminent)
                        .disabled(!canTest || isTesting)
                }
                if let testResult, !isTesting {
                    ConnectionTestPill(result: testResult)
                }
                if isTesting {
                    ProgressView().controlSize(.small)
                }

                Spacer(minLength: 0)
            }

            Color.clear.frame(height: 18)

            // One note, as the design has it. Where the text goes is already stated
            // on the card that chose this path.
            OnboardingBullet(text: String(localized: "ai_cloud_keychain_note"), isEmphasised: true)
        }
        .onAppear { loadValues() }
        .onChange(of: vendor) { _, _ in
            testResult = nil
            loadValues()
        }
    }

    @ViewBuilder
    private func fieldRow(_ field: LLMField) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            OnboardingFieldLabel(text: String(localized: field.labelKey))

            let binding = Binding(
                get: { values[field.id] ?? "" },
                set: { newValue in
                    values[field.id] = newValue
                    aiSettings.setValue(newValue, for: field, vendor: vendor)
                    onEdit(vendor)
                }
            )

            if field.isSecret {
                // SecureField so a pasted key isn't left on screen.
                SecureField(field.placeholder ?? "", text: binding)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .font(.system(size: 13, design: .monospaced))
            } else {
                TextField(field.placeholder ?? "", text: binding)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .font(.system(size: 13, design: .monospaced))
            }
        }
    }

    /// "Anthropic Claude ✓" — so a user with several keys can see which are set up.
    private func label(for candidate: LLMVendor) -> String {
        var label = candidate.displayName
        if candidate.isRecommended {
            label += " (\(String(localized: "ai_recommended")))"
        }
        if aiSettings.isConfigured(candidate) {
            label += " ✓"
        }
        return label
    }

    private func loadValues() {
        var loaded: [String: String] = [:]
        for field in vendor.fields {
            loaded[field.id] = aiSettings.value(for: field, vendor: vendor)
        }
        values = loaded
    }

    /// Promote on success only: a key that doesn't work must not become the live
    /// engine, or the user's next dictation silently falls back to raw text.
    private func activate() {
        isTesting = true
        testResult = nil
        let candidate = vendor
        Task {
            let result = await AIEngine.shared.testConnection(vendor: candidate)
            if result == .ok {
                aiSettings.vendor = candidate
            }
            testResult = result
            isTesting = false
        }
    }
}
