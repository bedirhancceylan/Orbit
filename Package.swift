// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Orbit",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "Orbit", targets: ["Desk"])],
    targets: [
        .target(name: "Engine"),
        .executableTarget(name: "Desk", dependencies: ["Engine"]),
        .testTarget(name: "DeskTests", dependencies: ["Desk", "Engine"], path: "Tests")
    ], swiftLanguageModes: [.v5]
)
