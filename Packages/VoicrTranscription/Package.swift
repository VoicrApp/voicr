// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VoicrTranscription",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "VoicrTranscription", targets: ["VoicrTranscription"]),
    ],
    dependencies: [
        .package(path: "../VoicrCore"),
        // WhisperKit — the restructured Argmax OSS SDK; the same line MeetingMemo
        // ships in production.
        //
        // Pinned `exact` on purpose. This dependency decides how a Core ML model
        // is loaded and decoded, so an unattended patch bump could change
        // transcription behavior on a fresh clone or in CI with nothing in the
        // diff to explain it. Bumps are deliberate: raise the version, run the
        // package tests, dictate for real, then commit.
        .package(url: "https://github.com/argmaxinc/WhisperKit", exact: "1.2.0"),
    ],
    targets: [
        .target(
            name: "VoicrTranscription",
            dependencies: [
                .product(name: "VoicrCore", package: "VoicrCore"),
                .product(name: "WhisperKit", package: "WhisperKit"),
            ]
        ),
        .testTarget(
            name: "VoicrTranscriptionTests",
            dependencies: ["VoicrTranscription"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
