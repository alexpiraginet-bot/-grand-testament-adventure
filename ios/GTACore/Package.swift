// swift-tools-version: 5.10
import PackageDescription

// Pure game logic. Only Foundation and the vendored Jolt Physics, so it also builds where there is no Apple SDK.
let package = Package(
    name: "GTACore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GTACore", targets: ["GTACore"])],
    targets: [
        // Sources/CJolt/README.md explains the settings.
        .target(
            name: "CJolt",
            exclude: [
                "LICENSE", "README.md", "Jolt/Jolt.cmake", "Jolt/Jolt.natvis", "Jolt/Shaders",
                "Jolt/Physics/Collision/Shape/TaperedCapsuleShape.gliffy",
                "Jolt/Compute/CPU", "Jolt/Compute/DX12", "Jolt/Compute/MTL", "Jolt/Compute/VK",
            ],
            publicHeadersPath: "include",
            cxxSettings: [
                .headerSearchPath("."),
                .define("JPH_CROSS_PLATFORM_DETERMINISTIC"),
                .unsafeFlags(["-O2", "-ffp-contract=off"]),
            ],
            linkerSettings: [.linkedLibrary("c++", .when(platforms: [.iOS, .macOS]))]
        ),
        .target(name: "CBlocks", cSettings: [.unsafeFlags(["-O2", "-Wno-psabi"])]),
        .target(name: "GTACore", dependencies: ["CJolt", "CBlocks"], resources: [.copy("Resources/objetos.json")]),
        .testTarget(name: "GTACoreTests", dependencies: ["GTACore"], resources: [.copy("Fixtures")]),
    ],
    cxxLanguageStandard: .cxx17
)
