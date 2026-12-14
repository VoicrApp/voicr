import SwiftUI
import VoicrCore
import VoicrIntelligence

/// Step 7 — pick an AI engine, or skip.
///
/// Two layouts in one step, matching the design: choose how AI runs, then — only
/// for the paths that need it — configure it. The configure layout is a *branch* of
/// this step, so it shares step 7's progress marker.
///
/// The only skippable step. Without AI, Voicr still dictates, saves notes, expands
/// snippets and keeps history; it just pastes the raw transcript, and Rules and
/// Corrections stay off. The skip button says exactly that.
struct AIEngineStep: View {
    @ObservedObject var model: OnboardingModel
    @ObservedObject private var aiSettings = AISettings.shared
    @ObservedObject private var aiEngine = AIEngine.shared

    @State private var stage: Stage = .choice
    @State private var pane: LLMVendor.Pane = .onDevice
    @State private var cloudVendor: LLMVendor = .anthropic
    @State private var testResult: ConnectionTest?
    @State private var isTesting = false
    /// Why Apple Intelligence can't be used, or nil when it can. Re-read when the app
    /// activates, so turning it on in System Settings and coming back updates the card
    /// instead of leaving a dead option selected.
    @State private var appleUnavailability: AppleIntelligenceAdapter.Unavailability?
    /// Shown when the user picks On-Device while it can't run. The card stays live
    /// rather than greyed out — a disabled control explains nothing, whereas this
    /// says what's wrong and offers the fix.
    @State private var showAppleUnavailable = false

    private enum Stage {
        case choice
        case configure
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch stage {
            case .choice: choiceStage
            case .configure: configureStage
            }
        }
        .onAppear {
            refreshAppleAvailability()
            preselectPane()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshAppleAvailability()
        }
        .alert(
            appleUnavailability.map(AppleIntelligenceCopy.title) ?? "",
            isPresented: $showAppleUnavailable,
            presenting: appleUnavailability
        ) { reason in
            if AppleIntelligenceCopy.isFixableInSettings(reason) {
                Button(String(localized: "onboarding_open_system_settings")) {
                    AppleIntelligenceCopy.openSettings()
                }
            }
            Button(String(localized: "close"), role: .cancel) {}
        } message: { reason in
            Text(verbatim: AppleIntelligenceCopy.message(for: reason))
        }
    }

    // MARK: - Stage 1: how AI runs

    private var choiceStage: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(
                titleKey: "onboarding_ai_title",
                subtitleKey: "onboarding_ai_subtitle"
            )

            Color.clear.frame(height: 30)

            HStack(alignment: .top, spacing: 18) {
                OnboardingEngineCard(
                    glyph: "apple.logo",
                    name: String(localized: "onboarding_ai_card_ondevice_name"),
                    badge: appleUnavailability == nil
                        ? String(localized: "onboarding_ai_card_ondevice_badge")
                        : String(localized: "onboarding_ai_card_ondevice_badge_disabled"),
                    badgeTint: appleUnavailability == nil ? .accentColor : .orange,
                    detail: String(localized: "onboarding_ai_card_ondevice_detail"),
                    meta: appleMeta,
                    isSelected: pane == .onDevice,
                    height: 284,
                    action: chooseOnDevice
                )
                OnboardingEngineCard(
                    glyph: "key",
                    name: String(localized: "onboarding_ai_card_cloud_name"),
                    badge: String(localized: "onboarding_ai_card_cloud_badge"),
                    detail: String(localized: "onboarding_ai_card_cloud_detail"),
                    meta: String(localized: "onboarding_ai_card_cloud_meta"),
                    isSelected: pane == .cloud,
                    height: 284,
                    action: { select(.cloud) }
                )
                OnboardingEngineCard(
                    glyph: "shippingbox",
                    name: String(localized: "onboarding_ai_card_ollama_name"),
                    badge: String(localized: "onboarding_ai_card_ollama_badge"),
                    detail: String(localized: "onboarding_ai_card_ollama_detail"),
                    meta: String(localized: "onboarding_ai_card_ollama_meta"),
                    isSelected: pane == .ollama,
                    height: 284,
                    action: { select(.ollama) }
                )
            }

            Spacer(minLength: 12)

            qualityGuidance
            statusRow

            OnboardingFooter(
                onBack: { model.goBack() },
                // Last step, so on-device (which configures nothing) finishes here.
                primaryTitleKey: pane == .onDevice ? "onboarding_finish" : "onboarding_continue",
                isPrimaryDisabled: isTesting,
                onPrimary: leaveChoiceStage,
                skipTitleKey: "onboarding_ai_skip",
                onSkip: skip
            )
        }
    }

    /// Apple Intelligence can be unavailable at runtime even on macOS 26, so its
    /// meta line carries the reason rather than a fixed claim.
    private var appleMeta: String {
        guard let reason = appleUnavailability else {
            return String(localized: "onboarding_ai_card_ondevice_meta")
        }
        return AppleIntelligenceCopy.message(for: reason)
    }

    private func refreshAppleAvailability(keepSelection: Bool = false) {
        appleUnavailability = AppleIntelligenceAdapter.unavailability()
        // Never leave an unusable path selected — fall back to the cloud pane, which
        // works everywhere. Skipped while handling a click on the card itself, where
        // the dialog is about to explain the situation.
        if !keepSelection, appleUnavailability != nil, pane == .onDevice {
            pane = .cloud
        }
    }

    private func select(_ target: LLMVendor.Pane) {
        pane = target
        testResult = nil
    }

    /// Selecting On-Device explains itself when it can't run, instead of silently
    /// refusing the click.
    private func chooseOnDevice() {
        refreshAppleAvailability(keepSelection: true)
        if appleUnavailability != nil {
            showAppleUnavailable = true
            return
        }
        select(.onDevice)
    }

    /// On-device has nothing to configure, so it activates here; the other two need
    /// a key or a model first.
    private func leaveChoiceStage() {
        guard pane == .onDevice else {
            stage = .configure
            return
        }
        activate(vendor: .appleIntelligence)
    }

    // MARK: - Stage 2: configure

    private var configureStage: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(
                titleKey: pane == .cloud ? "onboarding_ai_configure_cloud_title" : "onboarding_ai_configure_ollama_title",
                subtitleKey: pane == .cloud ? "onboarding_ai_configure_cloud_subtitle" : "onboarding_ai_configure_ollama_subtitle"
            )

            Color.clear.frame(height: 24)

            // Scrolls because the field count is vendor-driven: Anthropic needs one
            // field, Custom OpenAI three, Bedrock four. Without this the footer was
            // pushed out of a window that can neither scroll nor resize.
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if pane == .cloud {
                        CloudProviderPane(
                            vendor: $cloudVendor,
                            testResult: $testResult,
                            isTesting: $isTesting
                        )
                    } else {
                        OllamaPane(testResult: $testResult, isTesting: $isTesting)
                    }
                }
                .padding(.trailing, 2)
            }
            .frame(maxHeight: .infinity)

            Spacer(minLength: 8)

            // No status row here: the pane shows its outcome inline beside its own
            // Test button, and two reports of one result is one too many.
            OnboardingFooter(
                onBack: { stage = .choice },
                primaryTitleKey: "onboarding_finish",
                isPrimaryDisabled: isTesting || !aiEngine.isConfigured,
                onPrimary: { model.advance() },
                skipTitleKey: aiEngine.isConfigured ? nil : "onboarding_ai_skip",
                onSkip: aiEngine.isConfigured ? nil : skip
            )
        }
    }

    // MARK: - Status

    /// Explain the quality trade-off while the user is making the choice. This is
    /// deliberately informational rather than a confirmation dialog: both local
    /// paths are valid, but privacy and convenience do not guarantee equal rewrite
    /// quality for every task or language.
    @ViewBuilder
    private var qualityGuidance: some View {
        switch pane {
        case .onDevice where appleUnavailability == nil:
            OnboardingInfoRow(message: String(localized: "onboarding_ai_quality_apple"))
                .padding(.bottom, 10)
        case .ollama:
            OnboardingInfoRow(message: String(localized: "onboarding_ai_quality_ollama"))
                .padding(.bottom, 10)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        if isTesting {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(String(localized: "ai_testing"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding(.bottom, 8)
        } else if let result = testResult {
            HStack(spacing: 6) {
                Image(systemName: result == .ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(result == .ok ? Color.green : Color.orange)
                Text(verbatim: ConnectionTestCopy.message(for: result))
                    .font(.system(size: 12))
                    .foregroundStyle(result == .ok ? Color.green : .secondary)
                Spacer(minLength: 0)
            }
            .padding(.bottom, 8)
        }
    }

    // MARK: - Actions

    /// Open on the path most likely to work: whatever is already configured, else
    /// on-device when Apple Intelligence is available, else cloud.
    private func preselectPane() {
        if let vendor = aiSettings.vendor {
            pane = vendor.pane
            if vendor.pane == .cloud { cloudVendor = vendor }
            return
        }
        pane = appleUnavailability == nil ? .onDevice : .cloud
    }

    /// Verify before promoting: an engine that doesn't answer must not become the
    /// live one, or the user's first dictation silently falls back to raw text.
    private func activate(vendor: LLMVendor) {
        isTesting = true
        testResult = nil
        Task {
            let result = await AIEngine.shared.testConnection(vendor: vendor)
            if result == .ok {
                aiSettings.vendor = vendor
                isTesting = false
                model.advance()
                return
            }
            testResult = result
            isTesting = false
        }
    }

    private func skip() {
        Log.ai.info("Onboarding: AI setup skipped")
        model.skip()
    }
}
