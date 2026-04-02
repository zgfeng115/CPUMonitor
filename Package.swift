// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CPUMonitor",
    platforms: [.macOS(.v13)],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "CPUMonitor",
            swiftSettings: [.enableExperimentalFeature("StrictConcurrency")]
        )
    ]
)