// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Auricula",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Auricula", targets: ["Auricula"]),
        .library(name: "AuriculaCore", targets: ["AuriculaCore"]),
        // The app target of the Xcode project (xcode/project.yml) links this.
        .library(name: "AuriculaApp", targets: ["AuriculaApp"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1"),
    ],
    targets: [
        // Pure logic: protocols, settings, dB math, DSP. Foundation only, fully unit tested.
        .target(name: "AuriculaCore"),
        // App layer: Core Audio, CoreBluetooth, IOBluetooth, SwiftUI views.
        .target(
            name: "AuriculaApp",
            dependencies: ["AuriculaCore", .product(name: "Sparkle", package: "Sparkle")],
            resources: [.process("Resources")],
            linkerSettings: [
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreGraphics"),
            ]
        ),
        .executableTarget(name: "Auricula", dependencies: ["AuriculaApp"]),
        .testTarget(name: "AuriculaCoreTests", dependencies: ["AuriculaCore"]),
        .testTarget(name: "AuriculaAppTests", dependencies: ["AuriculaApp", "AuriculaCore"]),
    ]
)
