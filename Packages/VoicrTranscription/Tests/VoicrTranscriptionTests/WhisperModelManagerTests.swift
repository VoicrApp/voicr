import Foundation
import Testing
@testable import VoicrTranscription

/// Exercises the filesystem state machine against an isolated temp root, so a
/// partial download can never be mistaken for a complete one.
@Suite("WhisperModelManager")
struct WhisperModelManagerTests {

    private func makeRoot() -> URL {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("voicr-models-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private static func createRequiredArtifacts(variant: String, root: URL) throws {
        let folder = WhisperModelManager.modelFolder(variant, modelsRoot: root)
        for path in WhisperModelManager.requiredArtifactPaths {
            let file = folder.appending(path: path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data("complete".utf8).write(to: file)
        }
    }

    @Test("Model folders are namespaced under the HuggingFace repo path")
    func folderLayout() {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let folder = WhisperModelManager.modelFolder("openai_whisper-small", modelsRoot: root)
        #expect(folder.path.hasSuffix("models/argmaxinc/whisperkit-coreml/openai_whisper-small"))
    }

    @Test("Staging lives inside the repo's HuggingFace cache, not next to the model")
    func stagingLayout() {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let staging = WhisperModelManager.stagingFolder("openai_whisper-small", modelsRoot: root)
        #expect(staging.path.contains(".cache/huggingface/download"))
        #expect(staging.path.hasSuffix("openai_whisper-small"))
    }

    @Test("A model needs both its marker and every required artifact")
    func markerGatesDownloadedState() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let variant = "openai_whisper-small"

        #expect(!WhisperModelManager.isDownloaded(variant: variant, modelsRoot: root))

        // Weights on disk but no marker — a cancelled or crashed download.
        let folder = WhisperModelManager.modelFolder(variant, modelsRoot: root)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("weights".utf8).write(to: folder.appendingPathComponent("model.mlmodelc"))
        #expect(!WhisperModelManager.isDownloaded(variant: variant, modelsRoot: root))

        // A stale marker from an older build still cannot promote a partial model.
        let marker = WhisperModelManager.completionMarker(variant, modelsRoot: root)
        try Data().write(to: marker)
        #expect(!WhisperModelManager.isDownloaded(variant: variant, modelsRoot: root))

        // Marker plus all required artifacts — now it is usable.
        try Self.createRequiredArtifacts(variant: variant, root: root)
        #expect(WhisperModelManager.isDownloaded(variant: variant, modelsRoot: root))
    }

    @Test("Cancellation swallowed by the underlying downloader cannot mark a partial model complete")
    func swallowedCancellationCleansPartialDownload() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let variant = "openai_whisper-small"
        let folder = WhisperModelManager.modelFolder(variant, modelsRoot: root)

        let task = Task {
            try await WhisperModelManager.download(
                variant: variant,
                expectedBytes: 1_000,
                modelsRoot: root,
                onProgress: { _ in }
            ) {
                try FileManager.default.createDirectory(
                    at: folder,
                    withIntermediateDirectories: true
                )
                try Data("partial".utf8).write(to: folder.appending(path: "config.json"))

                // Match WhisperKit 1.0's behavior: observe cancellation between
                // files, then return normally instead of throwing.
                while !Task.isCancelled { await Task.yield() }
            }
        }

        for _ in 0..<1_000 {
            if FileManager.default.fileExists(atPath: folder.path) { break }
            await Task.yield()
        }
        #expect(FileManager.default.fileExists(atPath: folder.path))

        task.cancel()
        do {
            try await task.value
            Issue.record("A cancelled partial download unexpectedly succeeded")
        } catch is CancellationError {
            // Expected: our post-download cancellation check converts the
            // underlying normal return back into cancellation.
        } catch {
            Issue.record("Expected CancellationError, got \(error)")
        }

        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(!WhisperModelManager.isDownloaded(variant: variant, modelsRoot: root))
    }

    @Test("A successful complete download publishes the marker")
    func successfulDownloadPublishesMarker() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let variant = "openai_whisper-small"

        try await WhisperModelManager.download(
            variant: variant,
            expectedBytes: 1_000,
            modelsRoot: root,
            onProgress: { _ in }
        ) {
            try Self.createRequiredArtifacts(variant: variant, root: root)
        }

        #expect(WhisperModelManager.isDownloaded(variant: variant, modelsRoot: root))
    }

    @Test("Delete removes both the model and its staging blobs")
    func deleteClearsStaging() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let variant = "openai_whisper-small"

        let folder = WhisperModelManager.modelFolder(variant, modelsRoot: root)
        let staging = WhisperModelManager.stagingFolder(variant, modelsRoot: root)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try Data().write(to: WhisperModelManager.completionMarker(variant, modelsRoot: root))
        try Data("partial".utf8).write(to: staging.appendingPathComponent("blob.incomplete"))

        WhisperModelManager.delete(variant: variant, modelsRoot: root)

        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(!FileManager.default.fileExists(atPath: staging.path))
        #expect(!WhisperModelManager.isDownloaded(variant: variant, modelsRoot: root))
    }

    @Test("Deleting one model leaves the others alone")
    func deleteIsScoped() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        for variant in ["openai_whisper-small", "openai_whisper-small.en"] {
            try Self.createRequiredArtifacts(variant: variant, root: root)
            try Data().write(to: WhisperModelManager.completionMarker(variant, modelsRoot: root))
        }

        WhisperModelManager.delete(variant: "openai_whisper-small", modelsRoot: root)

        #expect(!WhisperModelManager.isDownloaded(variant: "openai_whisper-small", modelsRoot: root))
        #expect(WhisperModelManager.isDownloaded(variant: "openai_whisper-small.en", modelsRoot: root))
    }

    @Test("Deleting the selected model chooses the first installed fallback")
    func installedFallbackExcludesDeletedModel() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        for variant in [WhisperVariant.smallEn, .mediumEn, .small] {
            try Self.createRequiredArtifacts(
                variant: variant.whisperKitVariant,
                root: root
            )
            try Data().write(
                to: WhisperModelManager.completionMarker(
                    variant.whisperKitVariant,
                    modelsRoot: root
                )
            )
        }

        WhisperModelManager.delete(
            variant: WhisperVariant.smallEn.whisperKitVariant,
            modelsRoot: root
        )
        let fallback = WhisperModelManager.downloadedFallback(
            excluding: .smallEn,
            modelsRoot: root,
            highRAM: true
        )

        #expect(fallback == .mediumEn)
    }

    @Test("Automatic fallback never promotes an ineligible large model")
    func installedFallbackRespectsRAMGate() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        try Self.createRequiredArtifacts(
            variant: WhisperVariant.largeV3Turbo.whisperKitVariant,
            root: root
        )
        try Data().write(
            to: WhisperModelManager.completionMarker(
                WhisperVariant.largeV3Turbo.whisperKitVariant,
                modelsRoot: root
            )
        )

        let fallback = WhisperModelManager.downloadedFallback(
            excluding: .small,
            modelsRoot: root,
            highRAM: false
        )

        #expect(fallback == nil)
    }

    @Test("repoBytes sums only regular files, and is zero for an empty root")
    func repoBytesCounting() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(WhisperModelManager.repoBytes(modelsRoot: root) == 0)

        let folder = WhisperModelManager.modelFolder("openai_whisper-small", modelsRoot: root)
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("nested", isDirectory: true),
            withIntermediateDirectories: true
        )
        try Data(repeating: 0, count: 1_024).write(to: folder.appendingPathComponent("a.bin"))
        try Data(repeating: 0, count: 2_048).write(
            to: folder.appendingPathComponent("nested/b.bin")
        )

        #expect(WhisperModelManager.repoBytes(modelsRoot: root) == 3_072)
    }

    @Test("The production models root is inside the app's own container")
    func productionRootIsScoped() {
        let path = WhisperModelManager.defaultModelsRoot.path
        #expect(path.contains("Application Support/VoicrDesktop/WhisperModels"))
    }
}
