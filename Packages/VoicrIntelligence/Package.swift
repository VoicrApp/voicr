// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VoicrIntelligence",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "VoicrIntelligence", targets: ["VoicrIntelligence"]),
    ],
    dependencies: [
        .package(path: "../VoicrCore"),
    ],
    targets: [
        .target(
            name: "VoicrIntelligence",
            dependencies: [
                .product(name: "VoicrCore", package: "VoicrCore"),
            ]
        ),
        .testTarget(
            name: "VoicrIntelligenceTests",
            dependencies: ["VoicrIntelligence"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
