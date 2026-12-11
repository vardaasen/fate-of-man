// swift-tools-version: 6.0
// FOM-04: FateCore (bibliotek) + fate (CLI). FOM-05: FateMonitor (macOS-monitor).
// Ingen eksterne avhengigheter, bare systemrammeverk (se plan/04-fate-core-cli.md og plan/05-macos-toolbar-monitor.md).
import PackageDescription

let package = Package(
    name: "FateOfMan",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "FateCore", targets: ["FateCore"]),
        .executable(name: "fate", targets: ["fate"]),
        .executable(name: "FateMonitor", targets: ["FateMonitor"]),
    ],
    targets: [
        .target(name: "FateCore"),
        .executableTarget(name: "fate", dependencies: ["FateCore"]),
        .executableTarget(name: "FateMonitor", dependencies: ["FateCore"]),
        .testTarget(name: "FateCoreTests", dependencies: ["FateCore", "FateMonitor"], exclude: ["Golden"]),
    ],
    swiftLanguageModes: [.v6]
)
