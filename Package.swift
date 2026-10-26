// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GasTracker",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "GasTrackerKit",
            targets: ["GasTrackerKit"]
        ),
    ],
    targets: [
        .target(
            name: "GasTrackerKit",
            dependencies: [],
            path: "Sources/GasTrackerKit"
        ),
        .testTarget(
            name: "GasTrackerKitTests",
            dependencies: ["GasTrackerKit"],
            path: "Tests/GasTrackerKitTests"
        )
    ]
)
