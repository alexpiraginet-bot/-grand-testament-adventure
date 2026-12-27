// swift-tools-version:5.10
import PackageDescription
import Foundation
let core = ProcessInfo.processInfo.environment["GTACORE"]!
let old: [SwiftSetting] = [.unsafeFlags(["-Ounchecked"])]
let package = Package(name: "previa", dependencies: [.package(path: core)], targets: [
    .target(name: "SoftCard", cxxSettings: [.unsafeFlags(["-O3", "-march=native", "-fno-math-errno", "-fno-trapping-math", "-w"])], linkerSettings: [.linkedLibrary("z")]),
    .target(name: "Metal", dependencies: ["SoftCard", .product(name: "GTACore", package: "GTACore")], swiftSettings: old),
    .target(name: "SwiftUI", swiftSettings: old),
    .executableTarget(name: "Previa", dependencies: ["Metal", "SwiftUI", .product(name: "GTACore", package: "GTACore")], swiftSettings: [.define("PREVIA")]),
], cxxLanguageStandard: .cxx20)
