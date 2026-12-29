// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "Yishi",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v26),
        .iOS(.v27)
    ],
    products: [
        .library(
            name: "YishiCore",
            targets: ["YishiCore"]
        ),
        .library(
            name: "YishiUI",
            targets: ["YishiUI"]
        ),
        .library(
            name: "YishiReplayRoom",
            targets: ["YishiReplayRoom"]
        ),
        .library(
            name: "YishiLiveActivity",
            targets: ["YishiLiveActivity"]
        ),
        .library(
            name: "YishiSync",
            targets: ["YishiSync"]
        ),
        .library(
            name: "YishiWidgets",
            targets: ["YishiWidgets"]
        ),
        .executable(
            name: "YishiApp",
            targets: ["YishiApp"]
        )
    ],
    targets: [
        .target(
            name: "YishiCore"
        ),
        .target(
            name: "YishiUI",
            dependencies: ["YishiCore"],
            resources: [.process("Localizable.xcstrings")]
        ),
        .target(
            name: "YishiReplayRoom",
            dependencies: ["YishiCore", "YishiUI"],
            resources: [.process("DayReplay.metal"), .copy("Assets")]
        ),
        .target(
            name: "YishiLiveActivity",
            dependencies: ["YishiCore", "YishiUI"]
        ),
        .target(
            name: "YishiSync",
            dependencies: ["YishiCore"]
        ),
        .target(
            name: "YishiWidgets",
            dependencies: ["YishiCore", "YishiUI"],
            resources: [.process("Localizable.xcstrings")]
        ),
        .executableTarget(
            name: "YishiApp",
            dependencies: ["YishiCore", "YishiUI", "YishiReplayRoom", "YishiSync"]
        ),
        .testTarget(
            name: "YishiSyncTests",
            dependencies: ["YishiCore", "YishiSync"]
        ),
        .testTarget(
            name: "YishiCoreTests",
            dependencies: ["YishiCore"]
        ),
        .testTarget(
            name: "YishiLiveActivityTests",
            dependencies: ["YishiCore", "YishiLiveActivity"]
        ),
        .testTarget(
            name: "YishiReplayRoomTests",
            dependencies: ["YishiCore", "YishiUI", "YishiReplayRoom"]
        ),
        .testTarget(
            name: "YishiBDDTests",
            dependencies: ["YishiCore", "YishiSync", "YishiUI"]
        ),
        .testTarget(
            name: "YishiUITests",
            dependencies: ["YishiCore", "YishiUI"]
        ),
        .testTarget(
            name: "YishiWidgetsTests",
            dependencies: ["YishiCore", "YishiUI", "YishiWidgets"]
        )
    ]
)
