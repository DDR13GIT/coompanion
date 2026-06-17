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
        .executableTarget(
            name: "CoompanionTests",
            dependencies: ["CoompanionCore", "CoompanionAI"],
            path: "Tests/CoompanionTests"
        ),
    ]
)
