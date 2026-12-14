// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VoicrCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "VoicrCore", targets: ["VoicrCore"]),
    ],
    targets: [
        .target(name: "VoicrCore"),
        .testTarget(name: "VoicrCoreTests", dependencies: ["VoicrCore"]),
    ],
    swiftLanguageModes: [.v6]
)
