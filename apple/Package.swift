// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Yishi",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v26),
        .iOS(.v26)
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
            dependencies: ["YishiCore", "YishiUI", "YishiSync"]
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
            name: "YishiBDDTests",
            dependencies: ["YishiCore", "YishiSync", "YishiUI"]
        ),
        .testTarget(
            name: "YishiUITests",
            dependencies: ["YishiCore", "YishiUI"]
        )
    ]
)
