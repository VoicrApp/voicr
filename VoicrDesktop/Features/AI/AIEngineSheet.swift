import SwiftUI
import VoicrIntelligence

/// The "change AI engine" modal.
///
/// Three tabs, one per way of running AI, each owning its full configuration —
/// rather than an inline row that grew a picker and a fragment of a pane. The
/// panes are the same ones onboarding uses, so setup and Settings can't drift.
///
/// There is nothing to save: a pane promotes its vendor the moment its test
/// passes, so the footer reports what is live right now and Done closes — unless
/// the user typed a cloud key that was never tested, which Done offers to use.
struct AIEngineSheet: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject private var aiSettings = AISettings.shared
    @ObservedObject private var aiEngine = AIEngine.shared

    @State private var pane: LLMVendor.Pane = .onDevice
    @State private var cloudVendor: LLMVendor = .anthropic
    @State private var testResult: ConnectionTest?
    @State private var isTesting = false
    /// Why Apple Intelligence can't run, or nil when it can. Re-read on activation
    /// so turning it on in System Settings and coming back updates the tab.
    @State private var appleUnavailability: AppleIntelligenceAdapter.Unavailability?
    /// Cloud vendors whose fields the user changed while the sheet was open.
    @State private var editedVendors: Set<LLMVendor> = []
    /// The vendor the "Start using …?" alert offers on Done, while it's up.
    @State private var pendingVendor: LLMVendor?

    var body: some View {
        VStack(spacing: 0) {
            header
            tabBar
            Divider()
            paneScroll
            Divider()
            footer
        }
        .frame(width: 600, height: 560)
        .onAppear {
            refreshAppleAvailability()
            preselectPane()
        }
        .onChange(of: pane) { _, _ in testResult = nil }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshAppleAvailability()
        }
        .alert(
            pendingVendor.map { String(localized: "ai_unused_key_title \($0.displayName)") } ?? "",
            isPresented: Binding(
                get: { pendingVendor != nil },
                set: { if !$0 { pendingVendor = nil } }
            ),
            presenting: pendingVendor
        ) { vendor in
            Button(String(localized: "ai_test_and_use")) { activateAndClose(vendor) }
            Button(String(localized: "later"), role: .cancel) { dismiss() }
        } message: { _ in
            Text(String(localized: "ai_unused_key_message"))
        }
    }

    // MARK: - Chrome

    private var header: some View {
        Text(String(localized: "settings_ai_engine"))
            .font(.headline)
            .padding(.top, 18)
            .padding(.bottom, 14)
    }

    private var tabBar: some View {
        OnboardingTabBar(
            tabs: [
                (tab: LLMVendor.Pane.onDevice, titleKey: "onboarding_ai_pane_ondevice"),
                (tab: LLMVendor.Pane.cloud, titleKey: "onboarding_ai_pane_cloud"),
                (tab: LLMVendor.Pane.ollama, titleKey: "onboarding_ai_pane_ollama"),
            ],
            selection: $pane
        )
        .padding(.bottom, 16)
    }

    private var paneScroll: some View {
        ScrollView {
            paneContent
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
        }
    }

    @ViewBuilder
    private var paneContent: some View {
        switch pane {
        case .onDevice:
            AppleIntelligencePane(
                testResult: $testResult,
                isTesting: $isTesting,
                unavailability: appleUnavailability
            )
        case .cloud:
            CloudProviderPane(
                vendor: $cloudVendor,
                testResult: $testResult,
                isTesting: $isTesting,
                onEdit: { editedVendors.insert($0) }
            )
        case .ollama:
            OllamaPane(testResult: $testResult, isTesting: $isTesting)
        }
    }

    /// Always says which engine is live, so a Test & Use in any tab confirms itself
    /// without the user closing the sheet to find out.
    private var footer: some View {
        HStack(spacing: 10) {
            Image(systemName: aiEngine.isConfigured ? "checkmark.circle.fill" : "minus.circle")
                .font(.system(size: 13))
                .foregroundStyle(aiEngine.isConfigured ? Color.green : .secondary)
            Text(verbatim: aiEngine.activeEngineName ?? String(localized: "settings_ai_none"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Button(String(localized: "settings_ai_done"), action: close)
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    // MARK: - Actions

    /// Open on the path most likely to be what the user wants: whatever is already
    /// configured, else on-device when it's available, else cloud.
    private func preselectPane() {
        if let vendor = aiSettings.vendor {
            pane = vendor.pane
            if vendor.pane == .cloud { cloudVendor = vendor }
            return
        }
        pane = appleUnavailability == nil ? .onDevice : .cloud
    }

    private func refreshAppleAvailability() {
        appleUnavailability = AppleIntelligenceAdapter.unavailability()
    }

    /// Done closes, unless the user entered a key that isn't in use yet.
    private func close() {
        if let vendor = Self.vendorAwaitingActivation(
            pane: pane,
            shownCloudVendor: cloudVendor,
            editedVendors: editedVendors,
            activeVendor: aiSettings.vendor,
            isTesting: isTesting,
            isConfigured: aiSettings.isConfigured
        ) {
            pendingVendor = vendor
            return
        }
        dismiss()
    }

    /// The cloud vendor to offer on Done, or nil to just close.
    ///
    /// A key saves as it's typed and the picker marks it ✓, but the engine
    /// switches only when Test & Use passes. Closing at that point used to leave
    /// the old engine live while the sheet said the new key was set up.
    ///
    /// Asks only about the vendor on screen, only when its fields were edited in
    /// this sheet and are complete, and not while a test is running — that test
    /// promotes the vendor itself if it passes.
    static func vendorAwaitingActivation(
        pane: LLMVendor.Pane,
        shownCloudVendor: LLMVendor,
        editedVendors: Set<LLMVendor>,
        activeVendor: LLMVendor?,
        isTesting: Bool,
        isConfigured: (LLMVendor) -> Bool
    ) -> LLMVendor? {
        guard pane == .cloud,
              !isTesting,
              editedVendors.contains(shownCloudVendor),
              activeVendor != shownCloudVendor,
              isConfigured(shownCloudVendor)
        else { return nil }
        return shownCloudVendor
    }

    /// The alert's Test & Use: the same promote-on-success rule as the pane's own
    /// button. On failure the sheet stays open and the pane shows why beside it.
    private func activateAndClose(_ vendor: LLMVendor) {
        isTesting = true
        testResult = nil
        Task {
            let result = await AIEngine.shared.testConnection(vendor: vendor)
            isTesting = false
            if result == .ok {
                aiSettings.vendor = vendor
                dismiss()
            } else {
                testResult = result
            }
        }
    }
}
