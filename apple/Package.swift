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
        .executableTarget(
            name: "YishiApp",
            dependencies: ["YishiCore", "YishiUI"]
        ),
        .testTarget(
            name: "YishiCoreTests",
            dependencies: ["YishiCore"]
        )
    ]
)
