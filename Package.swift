// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Auricula",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Auricula", targets: ["Auricula"]),
        .library(name: "AuriculaCore", targets: ["AuriculaCore"]),
    ],
    targets: [
        // Pure logic: protocols, settings, dB math, DSP. Foundation only, fully unit tested.
        .target(name: "AuriculaCore"),
        // App layer: Core Audio, CoreBluetooth, IOBluetooth, SwiftUI views.
        .target(
            name: "AuriculaApp",
            dependencies: ["AuriculaCore"],
            linkerSettings: [
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("IOBluetooth"),
            ]
        ),
        .executableTarget(name: "Auricula", dependencies: ["AuriculaApp"]),
        .testTarget(name: "AuriculaCoreTests", dependencies: ["AuriculaCore"]),
    ]
)
