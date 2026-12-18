// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Vyt",
    platforms: [.macOS(.v15)],
    targets: [
        // Everything that talks to the service. No UI, so `swift test` runs without the app.
        .target(name: "Client"),
        .executableTarget(name: "Vyt", dependencies: ["Client"]),
        .testTarget(name: "ClientTests", dependencies: ["Client"], resources: [.copy("Fixtures")]),
        .testTarget(name: "VytTests", dependencies: ["Vyt"]),
    ]
)
