// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Pendo",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Pendo"),
        .testTarget(name: "PendoTests", dependencies: ["Pendo"])
    ]
)
