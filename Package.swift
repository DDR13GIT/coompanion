// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Coompanion",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CoompanionCore"),
        .executableTarget(
            name: "Coompanion",
            dependencies: ["CoompanionCore"],
            resources: [.copy("Resources")]
        ),
        .testTarget(
            name: "CoompanionCoreTests",
            dependencies: ["CoompanionCore"],
            swiftSettings: [
                .unsafeFlags([
                    "-F", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
                ])
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-F", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks",
                    "-Xlinker", "-rpath",
                    "-Xlinker", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks",
                    "-Xlinker", "-rpath",
                    "-Xlinker", "/Library/Developer/CommandLineTools/Library/Developer/usr/lib"
                ])
            ]
        ),
    ]
)
