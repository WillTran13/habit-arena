// swift-tools-version:6.0
// Habit Arena engine: the Swift port of core/*.py (see docs/SWIFT_TRANSITION.md).
// ArenaCore has no UI code, so the Mac app and the phone app can share it.
import PackageDescription

let package = Package(
    name: "HabitArenaKit",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "ArenaCore", targets: ["ArenaCore"]),
        .executable(name: "arena", targets: ["arena"]),
    ],
    targets: [
        .systemLibrary(name: "CSQLite", path: "Sources/CSQLite"),
        .systemLibrary(name: "CZlib", path: "Sources/CZlib"),
        .target(name: "ArenaCore", dependencies: ["CSQLite", "CZlib"],
                swiftSettings: [.swiftLanguageMode(.v6)]),
        .executableTarget(name: "arena", dependencies: ["ArenaCore"],
                          swiftSettings: [.swiftLanguageMode(.v6)]),
        .testTarget(name: "ArenaCoreTests", dependencies: ["ArenaCore"],
                    swiftSettings: [.swiftLanguageMode(.v6)]),
    ]
)
