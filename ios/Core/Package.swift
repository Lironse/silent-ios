// swift-tools-version:5.9
import PackageDescription

// The pure logic (phrase -> app) lives here so `swift test` can run it on a Mac runner without a simulator.
// The app target compiles the same source file directly.
let package = Package(
    name: "SPCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "SPCore", targets: ["SPCore"])],
    targets: [
        .target(name: "SPCore"),
        .testTarget(name: "SPCoreTests", dependencies: ["SPCore"]),
    ]
)
