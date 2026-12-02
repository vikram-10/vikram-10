// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LiftCore",
    platforms: [.iOS("26.0"), .watchOS("26.0"), .macOS("26.0")],
    products: [
        .library(name: "LiftCore", targets: ["LiftCore"]),
        .library(name: "LiftData", targets: ["LiftData"]),
        .executable(name: "liftreplay", targets: ["liftreplay"]),
    ],
    targets: [
        // Pure Swift: no Apple-only frameworks, builds and tests on Linux too.
        .target(name: "LiftCore"),
        // SwiftData models; compiled only where SwiftData exists.
        .target(name: "LiftData", dependencies: ["LiftCore"]),
        .executableTarget(name: "liftreplay", dependencies: ["LiftCore"]),
        .testTarget(name: "LiftCoreTests", dependencies: ["LiftCore"]),
    ],
    swiftLanguageModes: [.v6]
)
