// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ThreeWars",
    platforms: [.macOS(.v14)],
    targets: [
        // Simulation only: no AppKit, Metal or audio, so it can be checked headlessly.
        .target(name: "SkyCore"),
        .executableTarget(name: "CoreCheck", dependencies: ["SkyCore"]),
        // Three atomic operations in C: Swift's own need macOS 15.
        .target(name: "CSkyAtomics"),
        // All sound, synthesized in code. Optimized in debug builds as well: otherwise it allocates
        // memory on the audio thread and is too slow to keep up.
        .target(
            name: "SkySound", dependencies: ["SkyCore", "CSkyAtomics"],
            swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]
        ),
        .executableTarget(name: "SoundCheck", dependencies: ["SkySound", "SkyCore"]),
        .executableTarget(name: "ThreeWars", dependencies: ["SkyCore", "SkySound"]),
        // Makes Resources/Maps from published measurements. The game does not need it.
        .executableTarget(name: "MapMaker", dependencies: ["SkyCore"]),
    ]
)
