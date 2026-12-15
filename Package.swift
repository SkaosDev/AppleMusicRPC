// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MusicRPC",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic (Discord frames, activity JSON, iTunes parsing): no AppKit, fully testable.
        .target(name: "MusicRPCCore"),
        // Menu bar app: talks to Music.app, the Discord socket and the system.
        .executableTarget(name: "MusicRPC", dependencies: ["MusicRPCCore"]),
        .testTarget(name: "MusicRPCTests", dependencies: ["MusicRPCCore"]),
    ]
)
