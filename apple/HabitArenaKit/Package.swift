// swift-tools-version:6.0
// Habit Arena engine: the Swift port of core/*.py (see docs/SWIFT_TRANSITION.md).
// ArenaCore has no UI code, so the Mac app and the phone app can share it.
import PackageDescription

let package = Package(
    name: "HabitArenaKit",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "ArenaCore", targets: ["ArenaCore"]),
        .library(name: "ArenaSound", targets: ["ArenaSound"]),
        .executable(name: "arena", targets: ["arena"]),
        .executable(name: "arena-sounds", targets: ["arena-sounds"]),
        .library(name: "ArenaVoices", targets: ["ArenaVoices"]),
    ],
    dependencies: [
        // AudioKit, for the break music's second iteration (Will's yes, November 24, 2026): its
        // physical models (STK), synth and sampler (Dunne), oscillators, filters and reverbs
        // (Soundpipe). Only ArenaVoices uses them.
        .package(url: "https://github.com/AudioKit/AudioKit", from: "5.7.2"),
        .package(url: "https://github.com/AudioKit/AudioKitEX", from: "5.7.0"),
        .package(url: "https://github.com/AudioKit/SoundpipeAudioKit", from: "5.7.4"),
        .package(url: "https://github.com/AudioKit/STKAudioKit", from: "5.5.4"),
        .package(url: "https://github.com/AudioKit/DunneAudioKit", from: "5.6.2"),
    ],
    targets: [
        .systemLibrary(name: "CSQLite", path: "Sources/CSQLite"),
        .systemLibrary(name: "CZlib", path: "Sources/CZlib"),
        // Always optimized too: the phone app is installed from Xcode as a debug build, and the
        // engine reads the whole log on each change (a year of events: about 5 times faster).
        .target(name: "ArenaCore", dependencies: ["CSQLite", "CZlib"],
                swiftSettings: [.swiftLanguageMode(.v6), .unsafeFlags(["-O"])]),
        .executableTarget(name: "arena", dependencies: ["ArenaCore"],
                          swiftSettings: [.swiftLanguageMode(.v6)]),
        .testTarget(name: "ArenaCoreTests", dependencies: ["ArenaCore"],
                    swiftSettings: [.swiftLanguageMode(.v6)]),
        // The sounds (docs/SOUND.md): no UI and no playback, so both apps and the tool share it.
        // Always optimized: sound math in a debug build is 50 times slower (the demo copy and
        // the self-test run debug builds).
        .target(name: "ArenaSound", swiftSettings: [.swiftLanguageMode(.v6), .unsafeFlags(["-O"])]),
        .executableTarget(name: "arena-sounds", dependencies: ["ArenaSound"],
                          swiftSettings: [.swiftLanguageMode(.v6)]),
        .testTarget(name: "ArenaSoundTests", dependencies: ["ArenaSound"],
                    swiftSettings: [.swiftLanguageMode(.v6)]),
        // AudioKit's instruments, rendered offline into samples as ArenaSound renders its own
        // (Swift 5 mode: AudioKit's types are not Sendable).
        .target(name: "ArenaVoices",
                dependencies: [
                    .product(name: "AudioKit", package: "AudioKit"),
                    .product(name: "AudioKitEX", package: "AudioKitEX"),
                    .product(name: "SoundpipeAudioKit", package: "SoundpipeAudioKit"),
                    .product(name: "STKAudioKit", package: "STKAudioKit"),
                    .product(name: "DunneAudioKit", package: "DunneAudioKit"),
                ],
                swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "ArenaVoicesTests", dependencies: ["ArenaVoices"],
                    swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
