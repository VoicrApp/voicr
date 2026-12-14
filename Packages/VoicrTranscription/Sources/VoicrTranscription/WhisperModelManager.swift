import Foundation
import WhisperKit
import VoicrCore

/// Downloads, locates, and verifies WhisperKit Core ML models.
///
/// The on-disk layout is rooted at `defaultModelsRoot` in production. The pure
/// path-derivation and the marker/staging/delete filesystem state machine are
/// also exposed as `modelsRoot:`-parameterized internals so they can be tested
/// against an isolated temp directory without touching the real container.
///
/// Ported from MeetingMemo's `WhisperModelManager`.
public enum WhisperModelManager {
    private static let repo = "argmaxinc/whisperkit-coreml"

    /// Files common to every WhisperKit model we offer. A completion marker alone
    /// is not enough: older builds could write it after WhisperKit swallowed task
    /// cancellation, leaving only the first few files of a multi-GB model.
    static let requiredArtifactPaths = [
        "config.json",
        "generation_config.json",
        "AudioEncoder.mlmodelc/model.mil",
        "AudioEncoder.mlmodelc/weights/weight.bin",
        "MelSpectrogram.mlmodelc/model.mil",
        "MelSpectrogram.mlmodelc/weights/weight.bin",
        "TextDecoder.mlmodelc/model.mil",
        "TextDecoder.mlmodelc/weights/weight.bin",
    ]

    enum DownloadError: Error {
        case incompleteModel(missingArtifact: String)
    }

    /// Folder under the app's Application Support container where models live.
    static var defaultModelsRoot: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appending(path: "VoicrDesktop/WhisperModels", directoryHint: .isDirectory)
    }

    /// Root of the downloaded HuggingFace repo — holds every variant folder plus
    /// the `.cache` staging area in-progress downloads stream into.
    static func repoRoot(modelsRoot: URL) -> URL {
        modelsRoot.appending(path: "models/argmaxinc/whisperkit-coreml", directoryHint: .isDirectory)
    }

    /// Deterministic on-disk folder for a model variant, under an explicit root.
    static func modelFolder(_ variant: String, modelsRoot: URL) -> URL {
        repoRoot(modelsRoot: modelsRoot).appending(path: variant, directoryHint: .isDirectory)
    }

    /// Deterministic on-disk folder for a model variant. Public so the
    /// transcription layer resolves the same path for loading without
    /// re-deriving it (single source of truth).
    public static func modelFolder(_ variant: String) -> URL {
        modelFolder(variant, modelsRoot: defaultModelsRoot)
    }

    /// HuggingFace download staging for a variant's in-progress files.
    static func stagingFolder(_ variant: String, modelsRoot: URL) -> URL {
        repoRoot(modelsRoot: modelsRoot)
            .appending(path: ".cache/huggingface/download", directoryHint: .isDirectory)
            .appending(path: variant, directoryHint: .isDirectory)
    }

    /// Marker file written *only* after a fully successful download, so a
    /// cancelled or partial download is never mistaken for a complete one.
    static func completionMarker(_ variant: String, modelsRoot: URL) -> URL {
        modelFolder(variant, modelsRoot: modelsRoot).appending(path: ".voicr-complete")
    }

    /// Whether `variant` has been downloaded to completion, under an explicit root.
    static func isDownloaded(variant: String, modelsRoot: URL) -> Bool {
        FileManager.default.fileExists(
            atPath: completionMarker(variant, modelsRoot: modelsRoot).path
        ) && missingRequiredArtifact(variant: variant, modelsRoot: modelsRoot) == nil
    }

    /// Whether `variant` has been downloaded to completion.
    public static func isDownloaded(variant: String) -> Bool {
        isDownloaded(variant: variant, modelsRoot: defaultModelsRoot)
    }

    /// Whether *any* catalog model is on disk — the "can this Mac dictate with
    /// WhisperKit right now" question onboarding and the router both ask.
    public static var hasAnyDownloadedModel: Bool {
        WhisperVariant.all.contains { isDownloaded(variant: $0.whisperKitVariant) }
    }

    /// Selects a deterministic installed replacement after a model is removed.
    /// Catalog order is the user-facing preference order, and RAM-gated models
    /// are never promoted automatically on a Mac that cannot safely run them.
    public static func downloadedFallback(
        excluding removed: WhisperVariant,
        highRAM: Bool = SystemProfile.hasHighRAM
    ) -> WhisperVariant? {
        downloadedFallback(
            excluding: removed,
            modelsRoot: defaultModelsRoot,
            highRAM: highRAM
        )
    }

    static func downloadedFallback(
        excluding removed: WhisperVariant,
        modelsRoot: URL,
        highRAM: Bool
    ) -> WhisperVariant? {
        WhisperVariant.eligible(highRAM: highRAM).first { candidate in
            candidate != removed
                && isDownloaded(
                    variant: candidate.whisperKitVariant,
                    modelsRoot: modelsRoot
                )
        }
    }

    /// Removes a downloaded model + its staging blobs from disk, under a root.
    static func delete(variant: String, modelsRoot: URL) {
        try? FileManager.default.removeItem(at: modelFolder(variant, modelsRoot: modelsRoot))
        try? FileManager.default.removeItem(at: stagingFolder(variant, modelsRoot: modelsRoot))
    }

    /// Removes a downloaded model from disk.
    public static func delete(variant: String) {
        delete(variant: variant, modelsRoot: defaultModelsRoot)
    }

    /// Removes every downloaded model (the whole models root). Backs the
    /// "Delete all models" action in Settings → Transcription.
    public static func deleteAllDownloads() {
        try? FileManager.default.removeItem(at: defaultModelsRoot)
    }

    /// Total bytes every downloaded model occupies — shown as disk usage in
    /// Settings → Transcription.
    public static var totalBytesOnDisk: Int64 {
        repoBytes(modelsRoot: defaultModelsRoot)
    }

    /// Downloads `variant` to completion, reporting smooth byte-based progress
    /// (0...1). Partial files are removed on failure or cancellation, so a
    /// broken model is never left behind.
    public static func download(
        variant: String,
        expectedBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let root = defaultModelsRoot
        try await download(
            variant: variant,
            expectedBytes: expectedBytes,
            modelsRoot: root,
            onProgress: onProgress
        ) {
            _ = try await WhisperKit.download(
                variant: variant,
                downloadBase: root,
                from: repo
            )
        }
    }

    /// Testable download state machine. The injected operation also isolates our
    /// completion rules from WhisperKit's implementation details.
    static func download(
        variant: String,
        expectedBytes: Int64,
        modelsRoot root: URL,
        onProgress: @escaping @Sendable (Double) -> Void,
        operation: @escaping @Sendable () async throws -> Void
    ) async throws {
        let folder = modelFolder(variant, modelsRoot: root)
        VoicrLog.models.info(
            "Model download started variant=\(variant, privacy: .public) expectedBytes=\(expectedBytes, privacy: .public)"
        )
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: stagingFolder(variant, modelsRoot: root))

        // Bytes already in the repo (other variants) — subtracted out so the
        // poll reflects only this download's progress.
        let baseline = repoBytes(modelsRoot: root)

        let poll = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                if Task.isCancelled { break }
                let downloaded = max(0, repoBytes(modelsRoot: root) - baseline)
                let fraction = expectedBytes > 0 ? Double(downloaded) / Double(expectedBytes) : 0
                onProgress(min(0.99, fraction))
            }
        }

        do {
            // Tie the progress poll's lifetime to this task: if the caller
            // cancels (e.g. the onboarding window closes mid-download), stop the
            // 5 Hz disk-enumeration poll immediately rather than leaving it
            // running headless until the transfer happens to finish.
            _ = try await withTaskCancellationHandler {
                try await operation()
            } onCancel: {
                poll.cancel()
            }
            poll.cancel()

            // WhisperKit 1.0's snapshot loop returns its repo URL when cancellation
            // is observed between files instead of throwing. Never treat that return
            // as success. This is the race that previously produced a marker at 0–33%.
            try Task.checkCancellation()

            if let missing = missingRequiredArtifact(variant: variant, modelsRoot: root) {
                throw DownloadError.incompleteModel(missingArtifact: missing)
            }

            // Atomic marker publication is the final commit: readers see either no
            // marker or a complete marker, never an interrupted write.
            try Data().write(
                to: completionMarker(variant, modelsRoot: root),
                options: .atomic
            )
            try Task.checkCancellation()
            onProgress(1)
            VoicrLog.models.info(
                "Model download completed variant=\(variant, privacy: .public)"
            )
        } catch {
            poll.cancel()
            try? FileManager.default.removeItem(at: folder)
            // Also remove the HuggingFace staging dir — it retains partial
            // `.incomplete` blobs for resume, which otherwise leak forever for a
            // variant the user cancels and never returns to.
            try? FileManager.default.removeItem(at: stagingFolder(variant, modelsRoot: root))
            if Task.isCancelled {
                VoicrLog.models.notice(
                    "Model download cancelled variant=\(variant, privacy: .public)"
                )
            } else {
                VoicrLog.models.error(
                    "Model download failed variant=\(variant, privacy: .public) error=\(error.localizedDescription, privacy: .public)"
                )
            }
            throw error
        }
    }

    /// Returns the first missing or empty required artifact, if any.
    static func missingRequiredArtifact(variant: String, modelsRoot: URL) -> String? {
        let folder = modelFolder(variant, modelsRoot: modelsRoot)
        for path in requiredArtifactPaths {
            let url = folder.appending(path: path)
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true,
                  (values.fileSize ?? 0) > 0 else {
                return path
            }
        }
        return nil
    }

    /// Total bytes currently on disk across the whole model repo under `root`.
    static func repoBytes(modelsRoot: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: repoRoot(modelsRoot: modelsRoot),
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]
        ) else { return 0 }

        var total: Int64 = 0
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true {
                total += Int64(values?.fileSize ?? 0)
            }
        }
        return total
    }
}
