// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Coompanion",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CoompanionCore"),
        .target(
            name: "CoompanionAI",
            dependencies: ["CoompanionCore"]
        ),
        .executableTarget(
            name: "Coompanion",
            dependencies: ["CoompanionCore", "CoompanionAI"],
            resources: [.copy("Resources")]
        ),
        // Home-grown test harness run via `swift run CoompanionTests`.
        // XCTest is unavailable without full Xcode, and swift-testing's runner
        // is broken under command-line tools on this macOS, so tests are a
        // plain executable with real asserts + a non-zero exit on failure.
        .executableTarget(
            name: "CoompanionTests",
            dependencies: ["CoompanionCore", "CoompanionAI"],
            path: "Tests/CoompanionTests"
        ),
    ]
)
