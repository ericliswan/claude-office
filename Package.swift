// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClaudeOffice",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "ClaudeOffice"),
        .testTarget(name: "ClaudeOfficeTests", dependencies: ["ClaudeOffice"]),
    ]
)
