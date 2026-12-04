// swift-tools-version: 6.0
// FOM-04: FateCore (bibliotek) + fate (CLI). Ingen eksterne avhengigheter (se plan/04-fate-core-cli.md).
import PackageDescription

let package = Package(
    name: "FateOfMan",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "FateCore", targets: ["FateCore"]),
        .executable(name: "fate", targets: ["fate"]),
    ],
    targets: [
        .target(name: "FateCore"),
        .executableTarget(name: "fate", dependencies: ["FateCore"]),
        .testTarget(name: "FateCoreTests", dependencies: ["FateCore"]),
    ],
    swiftLanguageModes: [.v6]
)
