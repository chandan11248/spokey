// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Spokey",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Runs the Parakeet speech model on the Neural Engine. Its optional extras (text-to-speech etc.) are switched off.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.8", traits: [])
    ],
    targets: [
        .target(name: "SpokeyCore", dependencies: [.product(name: "FluidAudio", package: "FluidAudio")]),
        .executableTarget(name: "Spokey", dependencies: ["SpokeyCore"]),
        .testTarget(name: "SpokeyCoreTests", dependencies: ["SpokeyCore"]),
    ],
    swiftLanguageModes: [.v5]
)
