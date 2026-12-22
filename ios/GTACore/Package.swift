// swift-tools-version: 5.10
import PackageDescription

// Pure game logic. Only Foundation, so it also builds where there is no Apple SDK.
let package = Package(
    name: "GTACore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GTACore", targets: ["GTACore"])],
    targets: [
        .target(name: "GTACore"),
        .testTarget(name: "GTACoreTests", dependencies: ["GTACore"], resources: [.copy("Fixtures")]),
    ]
)
