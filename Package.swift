// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Croplight",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "Croplight",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "CroplightTests",
            dependencies: ["Croplight"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
