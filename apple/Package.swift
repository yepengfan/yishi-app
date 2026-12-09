// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Yishi",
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
            dependencies: ["YishiCore"]
        ),
        .target(
            name: "YishiLiveActivity",
            dependencies: ["YishiCore", "YishiUI"]
        ),
        .executableTarget(
            name: "YishiApp",
            dependencies: ["YishiCore", "YishiUI"]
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
            dependencies: ["YishiCore"]
        ),
        .testTarget(
            name: "YishiUITests",
            dependencies: ["YishiCore", "YishiUI"]
        )
    ]
)
