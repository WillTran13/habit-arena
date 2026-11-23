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
    ]
)
