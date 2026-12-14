import SwiftUI
import VoicrCore
import VoicrTranscription

/// Settings → Transcription: which engine runs, which Whisper models are on disk,
/// and how much space they take.
///
/// This is the only place to change the engine after setup — onboarding chooses one,
/// but a user who starts on Apple Speech and then needs a language it doesn't cover
/// has to be able to switch, download a model and delete the ones they don't want.
struct TranscriptionSettingsSection: View {
    @ObservedObject private var engineSettings = EngineSettings.shared

    @State private var phase: Phase = .idle
    @State private var downloadProgress: Double = 0
    @State private var downloadingVariant: String?
    @State private var downloadTask: Task<Void, Never>?
    @State private var appleAvailable: Bool?
    /// Bumped after a download or delete so on-disk state re-evaluates.
    @State private var diskGeneration = 0
    @State private var pendingDelete: WhisperVariant?
    @State private var showModelLoadingNotice = false

    private enum Phase: Equatable {
        case idle
        case downloading
        case failed(String)
    }

    var body: some View {
        SettingsSection(title: String(localized: "settings_transcription")) {
            VStack(spacing: 0) {
                enginePicker

                if engineSettings.engine == .whisperKit {
                    Divider().padding(.leading, 44)
                    ForEach(WhisperVariant.all) { variant in
                        modelRow(variant)
                        Divider().padding(.leading, 44)
                    }
                    diskUsageRow
                } else {
                    Divider().padding(.leading, 44)
                    appleLanguageRow
                }

                if case .failed(let message) = phase {
                    Divider().padding(.leading, 44)
                    SettingsRow {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(verbatim: message)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                }
            }
        }
        .task { await checkApple() }
        .onDisappear { downloadTask?.cancel() }
        .confirmationDialog(
            String(localized: "settings_model_delete_confirm"),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { variant in
            Button(String(localized: "delete"), role: .destructive) { delete(variant) }
            Button(String(localized: "cancel"), role: .cancel) { pendingDelete = nil }
        } message: { variant in
            Text(verbatim: variant.displayName)
        }
        .alert(
            String(localized: "settings_model_loading_title"),
            isPresented: $showModelLoadingNotice
        ) {
            Button(String(localized: "ok"), role: .cancel) {}
        } message: {
            Text(String(localized: "settings_model_loading_message"))
        }
    }

    // MARK: - Engine

    private var enginePicker: some View {
        SettingsRow {
            HStack {
                SettingsIcon(icon: "waveform", color: .blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "settings_transcription_engine"))
                        .font(.body)
                    Text(String(localized: engineSettings.engine == .appleSpeech
                                ? "settings_engine_apple_hint"
                                : "settings_engine_whisper_hint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Picker("", selection: Binding(
                    get: { engineSettings.engine },
                    set: { selectEngine($0) }
                )) {
                    Text(String(localized: "onboarding_engine_apple_name")).tag(TranscriptionEngine.appleSpeech)
                    Text(String(localized: "onboarding_engine_whisper_name")).tag(TranscriptionEngine.whisperKit)
                }
                .labelsHidden()
                .fixedSize()
                // Apple's engine needs macOS 26; offering it elsewhere would select
                // something that silently falls back to Whisper.
                .disabled(appleAvailable == false && engineSettings.engine == .whisperKit)
            }
        }
    }

    private var appleLanguageRow: some View {
        SettingsRow {
            HStack(alignment: .top) {
                SettingsIcon(icon: "globe", color: .teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "settings_engine_languages"))
                        .font(.body)
                    Text(String(localized: "settings_engine_apple_languages \(engineSettings.languageAvailability.codes.count)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
    }

    // MARK: - Models

    private func modelRow(_ variant: WhisperVariant) -> some View {
        _ = diskGeneration
        let isOnDisk = WhisperModelManager.isDownloaded(variant: variant.whisperKitVariant)
        // A configured download target is not an active model until its files
        // have passed integrity checks on disk.
        let isActive = isOnDisk && variant == engineSettings.whisperVariant
        let isGated = variant.requiresHighRAM && !SystemProfile.hasHighRAM
        let isDownloadingThis = phase == .downloading && downloadingVariant == variant.id

        return SettingsRow {
            HStack(spacing: 12) {
                SettingsIcon(icon: isActive ? "checkmark.circle.fill" : "circle", color: isActive ? .green : .gray)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(verbatim: variant.displayName)
                            .font(.body)
                        Text(verbatim: variant.isEnglishOnly
                             ? String(localized: "onboarding_model_english_only")
                             : String(localized: "onboarding_model_multilingual"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                    }
                    Text(verbatim: ByteCountFormatter.string(fromByteCount: variant.approximateBytes, countStyle: .file))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if isDownloadingThis {
                        ProgressView(value: downloadProgress)
                            .frame(maxWidth: 220)
                    }
                }

                Spacer()

                if isGated {
                    Text(String(localized: "onboarding_model_needs_ram"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.orange)
                } else if isDownloadingThis {
                    Button(String(localized: "cancel")) { downloadTask?.cancel() }
                        .controlSize(.small)
                } else if isOnDisk {
                    HStack(spacing: 8) {
                        if !isActive {
                            Button(String(localized: "settings_model_use")) {
                                useModel(variant)
                            }
                            .controlSize(.small)
                        }
                        Button(String(localized: "delete")) { pendingDelete = variant }
                            .controlSize(.small)
                    }
                } else {
                    Button(String(localized: "settings_model_download")) { download(variant) }
                        .controlSize(.small)
                        .disabled(phase == .downloading)
                }
            }
            .opacity(isGated ? 0.5 : 1)
        }
    }

    private var diskUsageRow: some View {
        _ = diskGeneration
        return SettingsRow {
            HStack {
                SettingsIcon(icon: "internaldrive", color: .indigo)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "settings_models_disk"))
                        .font(.body)
                    Text(verbatim: ByteCountFormatter.string(fromByteCount: downloadedBytes, countStyle: .file))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
    }

    /// Total bytes of models actually on disk — only the downloaded ones count, so
    /// this reflects reclaimable space rather than the catalog's total size.
    private var downloadedBytes: Int64 {
        _ = diskGeneration
        return WhisperVariant.all
            .filter { WhisperModelManager.isDownloaded(variant: $0.whisperKitVariant) }
            .reduce(0) { $0 + $1.approximateBytes }
    }

    // MARK: - Actions

    private func selectEngine(_ engine: TranscriptionEngine) {
        guard engine != engineSettings.engine else { return }
        engineSettings.engine = engine

        guard engine == .whisperKit,
              WhisperModelManager.isDownloaded(
                variant: engineSettings.whisperVariant.whisperKitVariant
              ) else { return }
        showModelLoadingNotice = true
    }

    private func useModel(_ variant: WhisperVariant) {
        guard variant != engineSettings.whisperVariant else { return }
        engineSettings.whisperVariant = variant
        showModelLoadingNotice = true
    }

    private func download(_ variant: WhisperVariant) {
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
                phase = .idle
                if variant == engineSettings.whisperVariant {
                    await engineSettings.prepareActiveEngine()
                }
            } catch {
                switch ModelDownloadFailureDisposition.resolve(
                    taskWasCancelled: Task.isCancelled
                ) {
                case .cancelledByUser:
                    phase = .idle
                    Log.models.notice(
                        "Settings model download cancelled by user: \(variant.id, privacy: .public)"
                    )
                case .failed:
                    phase = .failed(String(localized: "onboarding_transcription_download_failed"))
                    Log.models.error(
                        "Settings model download failed: \(variant.id, privacy: .public) - \(error.localizedDescription, privacy: .public)"
                    )
                }
            }
            diskGeneration += 1
            downloadingVariant = nil
            downloadTask = nil
        }
    }

    private func delete(_ variant: WhisperVariant) {
        pendingDelete = nil
        Task {
            await engineSettings.deleteWhisperModel(variant)
            diskGeneration += 1
        }
    }

    private func checkApple() async {
        guard SystemProfile.hasMacOS26 else {
            appleAvailable = false
            return
        }
        appleAvailable = !(await AppleSpeechEngine.supportedLanguageCodes()).isEmpty
    }
}
