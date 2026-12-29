// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PexiovCore",
    defaultLocalization: "zh-Hans",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "PexiovCore", targets: ["PexiovCore"]),
    ],
    targets: [
        .target(
            name: "PexiovCore",
            path: "Sources/PexiovCore",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "PexiovCoreTests",
            dependencies: ["PexiovCore"],
            path: "Tests/PexiovCoreTests"
        ),
    ]
)
