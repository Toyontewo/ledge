// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Ledge",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "LedgeCore"),
        .executableTarget(name: "Ledge", dependencies: ["LedgeCore"]),
        // `swift run LedgeChecks` runs the core test suite (Swift Testing macros need full Xcode).
        .executableTarget(name: "LedgeChecks", dependencies: ["LedgeCore"]),
    ]
)
