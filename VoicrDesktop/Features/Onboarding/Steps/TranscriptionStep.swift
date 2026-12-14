import SwiftUI
import VoicrCore
import VoicrTranscription

/// Step 5 — pick the transcription engine, and get a model onto disk.
///
/// Two layouts in one step, matching the design: the engine choice, and — only when
/// WhisperKit is chosen — the model list. The model list is a *branch* of this step
/// rather than a step of its own, so it shares step 5's progress marker.
///
/// Required either way: everything else in Voicr depends on turning speech into text.
struct TranscriptionStep: View {
    @ObservedObject var model: OnboardingModel
    @ObservedObject private var engineSettings = EngineSettings.shared

    @State private var appleSupport: AppleSupport = .checking
    @State private var stage: Stage = .engine
    @State private var phase: Phase = .idle
    @State private var downloadProgress: Double = 0
    @State private var downloadingVariant: String?
    @State private var downloadTask: Task<Void, Never>?
    /// Bumped after a download so the on-disk badges re-evaluate.
    @State private var diskGeneration = 0

    private enum Stage {
        case engine
        case model
    }

    private enum AppleSupport: Equatable {
        case checking
        case available
        /// macOS 26 is present but the engine can't handle any locale here.
        case unsupportedLocale
        case needsMacOS26
    }

    private enum Phase: Equatable {
        case idle
        case downloading
        case verifying
        case failed(String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch stage {
            case .engine: engineStage
            case .model: modelStage
            }
        }
        .task {
            await checkAppleSupport()
            await engineSettings.refreshLanguageAvailability()
        }
        .onDisappear {
            // A multi-GB transfer must not keep running headless if the window closes
            // — the app survives window close because of the menu bar item.
            downloadTask?.cancel()
        }
    }

    // MARK: - Stage 1: engine

    private var engineStage: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(
                titleKey: "onboarding_transcription_title",
                subtitleKey: "onboarding_transcription_subtitle"
            )

            Color.clear.frame(height: 30)

            HStack(alignment: .top, spacing: 20) {
                OnboardingEngineCard(
                    glyph: "apple.logo",
                    name: String(localized: "onboarding_engine_apple_name"),
                    badge: String(localized: "onboarding_engine_apple_badge"),
                    detail: appleDetail,
                    meta: String(localized: "onboarding_engine_apple_meta"),
                    isSelected: engineSettings.engine == .appleSpeech,
                    isDisabled: appleSupport != .available,
                    action: { engineSettings.engine = .appleSpeech }
                )
                OnboardingEngineCard(
                    glyph: "waveform",
                    name: String(localized: "onboarding_engine_whisper_name"),
                    badge: String(localized: "onboarding_engine_whisper_badge"),
                    detail: String(localized: "onboarding_engine_whisper_detail"),
                    meta: String(localized: "onboarding_engine_whisper_meta"),
                    isSelected: engineSettings.engine == .whisperKit,
                    action: { engineSettings.engine = .whisperKit }
                )
            }

            Spacer(minLength: 12)

            statusRow

            OnboardingFooter(
                onBack: { model.goBack() },
                primaryTitleKey: "onboarding_continue",
                isPrimaryDisabled: phase == .verifying,
                onPrimary: leaveEngineStage
            )
        }
    }

    private var appleDetail: String {
        switch appleSupport {
        case .checking: String(localized: "onboarding_engine_apple_checking")
        case .available: String(localized: "onboarding_engine_apple_detail")
        case .unsupportedLocale: String(localized: "onboarding_engine_apple_unsupported_locale")
        case .needsMacOS26: String(localized: "onboarding_engine_apple_needs_os")
        }
    }

    /// Whisper needs a model on disk, so choosing it opens the model list rather than
    /// moving straight to the next step.
    private func leaveEngineStage() {
        guard engineSettings.engine == .whisperKit else {
            verifyAndAdvance()
            return
        }
        phase = .idle
        stage = .model
    }

    // MARK: - Stage 2: model list

    private var modelStage: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 9) {
                    Text(String(localized: "onboarding_model_title"))
                        .font(.system(size: 25, weight: .bold))
                    Text(String(localized: "onboarding_model_subtitle"))
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 558, alignment: .leading)
                }
                Spacer(minLength: 12)
                OnboardingHardwareChip(text: hardwareSummary)
            }

            Color.clear.frame(height: 30)

            VStack(spacing: 12) {
                ForEach(WhisperVariant.all) { variant in
                    modelRow(variant)
                }
            }

            Spacer(minLength: 12)

            statusRow

            OnboardingFooter(
                onBack: { stage = .engine },
                primaryTitleKey: primaryTitleKey,
                isPrimaryDisabled: phase == .verifying || phase == .downloading,
                onPrimary: modelPrimaryAction
            )
        }
    }

    private func modelRow(_ variant: WhisperVariant) -> some View {
        _ = diskGeneration
        let isSelected = variant == engineSettings.whisperVariant
        let isOnDisk = WhisperModelManager.isDownloaded(variant: variant.whisperKitVariant)
        let isGated = variant.requiresHighRAM && !SystemProfile.hasHighRAM
        let isDownloadingThis = phase == .downloading && downloadingVariant == variant.id

        return Button {
            guard !isGated, phase != .downloading else { return }
            phase = .idle
            engineSettings.whisperVariant = variant
        } label: {
            HStack(spacing: 16) {
                Image(systemName: isSelected && !isGated ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected && !isGated ? Color.accentColor : Color.secondary.opacity(0.5))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(verbatim: variant.displayName)
                            .font(.system(size: 15, weight: .semibold))
                        if isOnDisk {
                            Text(String(localized: "onboarding_model_downloaded"))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color.green)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.green.opacity(0.14)))
                        }
                    }
                    Text(verbatim: coverageAndSize(variant))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)

                    if isDownloadingThis {
                        ProgressView(value: downloadProgress)
                            .frame(maxWidth: 502)
                            .padding(.top, 2)
                    }
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 4) {
                    if isGated {
                        Text(String(localized: "onboarding_model_needs_ram"))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.orange.opacity(0.14)))
                    } else {
                        Text(verbatim: ramText(variant))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    if isDownloadingThis {
                        Text(verbatim: downloadProgress.formatted(.percent.precision(.fractionLength(0))))
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: isDownloadingThis ? 78 : 64)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected && !isGated ? Color.accentColor.opacity(0.07) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isSelected && !isGated ? Color.accentColor : Color.primary.opacity(0.07),
                        lineWidth: isSelected && !isGated ? 1.5 : 1
                    )
            )
            .contentShape(Rectangle())
            .opacity(isGated ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .disabled(isGated || phase == .downloading)
    }

    private func coverageAndSize(_ variant: WhisperVariant) -> String {
        let coverage = variant.isEnglishOnly
            ? String(localized: "onboarding_model_english_only")
            : String(localized: "onboarding_model_multilingual")
        let size = ByteCountFormatter.string(fromByteCount: variant.approximateBytes, countStyle: .file)
        return "\(coverage)  ·  \(size)"
    }

    /// Rough working memory, derived from the model's own size rather than a second
    /// hardcoded table that could drift from the catalog.
    private func ramText(_ variant: WhisperVariant) -> String {
        let gigabytes = max(1, Int((Double(variant.approximateBytes) / 1_000_000_000 * 1.4).rounded()))
        return String(localized: "onboarding_model_ram \(gigabytes)")
    }

    private var hardwareSummary: String {
        String(localized: "onboarding_model_this_mac \(Int(SystemProfile.physicalRAMGB.rounded()))")
    }

    private var needsDownload: Bool {
        _ = diskGeneration
        return !WhisperModelManager.isDownloaded(variant: engineSettings.whisperVariant.whisperKitVariant)
    }

    private var primaryTitleKey: String {
        needsDownload ? "onboarding_download_model" : "onboarding_continue"
    }

    private func modelPrimaryAction() {
        if needsDownload {
            startDownload()
        } else {
            verifyAndAdvance()
        }
    }

    // MARK: - Status

    @ViewBuilder
    private var statusRow: some View {
        switch phase {
        case .idle, .downloading:
            EmptyView()
        case .verifying:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(String(localized: "onboarding_transcription_verifying"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding(.bottom, 8)
        case .failed(let message):
            OnboardingWarningRow(message: message)
                .padding(.bottom, 8)
        }
    }

    // MARK: - Actions

    private func startDownload() {
        let variant = engineSettings.whisperVariant
        phase = .downloading
        downloadingVariant = variant.id
        downloadProgress = 0
        downloadTask = Task {
            do {
                try await WhisperModelManager.download(
                    variant: variant.whisperKitVariant,
                    expectedBytes: variant.approximateBytes
                ) { fraction in
                    Task { @MainActor in
                        if phase == .downloading { downloadProgress = fraction }
                    }
                }
                diskGeneration += 1
                phase = .idle
                if variant == engineSettings.whisperVariant,
                   engineSettings.engine == .whisperKit {
                    // Start the expensive load as soon as the download lands;
                    // Continue/verification will reuse this same instance.
                    Task { await engineSettings.prepareActiveEngine() }
                }
            } catch {
                diskGeneration += 1
                switch ModelDownloadFailureDisposition.resolve(
                    taskWasCancelled: Task.isCancelled
                ) {
                case .cancelledByUser:
                    phase = .idle
                    Log.models.notice(
                        "Onboarding model download cancelled by user: \(variant.id, privacy: .public)"
                    )
                case .failed:
                    phase = .failed(String(localized: "onboarding_transcription_download_failed"))
                    Log.models.error(
                        "Onboarding model download failed: \(variant.id, privacy: .public) - \(error.localizedDescription, privacy: .public)"
                    )
                }
            }
            downloadingVariant = nil
            downloadTask = nil
        }
    }

    /// Confirms the engine actually works before advancing and leaves that same
    /// prepared instance resident for dictation. Better to fail here than on the
    /// user's first recording, and wasteful to load a throwaway verification copy.
    private func verifyAndAdvance() {
        phase = .verifying
        let engine = engineSettings.engine
        Task {
            do {
                let resolution = await TranscriptionEngineRouter.resolve(
                    selectedLanguage: SettingsManager.shared.currentLanguage
                )
                try await TranscriptionRuntime.shared.prepare(resolution)
                phase = .idle
                model.advance()
            } catch {
                phase = .failed(
                    engine == .appleSpeech
                        ? String(localized: "onboarding_transcription_verify_failed_apple")
                        : String(localized: "onboarding_transcription_verify_failed_whisper")
                )
            }
        }
    }

    private func checkAppleSupport() async {
        guard SystemProfile.hasMacOS26 else {
            appleSupport = .needsMacOS26
            if engineSettings.engine == .appleSpeech { engineSettings.engine = .whisperKit }
            return
        }
        let codes = await AppleSpeechEngine.supportedLanguageCodes()
        appleSupport = codes.isEmpty ? .unsupportedLocale : .available
        if appleSupport != .available, engineSettings.engine == .appleSpeech {
            engineSettings.engine = .whisperKit
        }
    }
}
