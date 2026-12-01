// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VanChessOnline",
    platforms: [
        .iOS(.v16),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "VanChessOnline",
            targets: ["VanChessOnline"]
        ),
    ],
    targets: [
        .target(
            name: "VanChessOnline",
            dependencies: []
        ),
        .testTarget(
            name: "VanChessOnlineTests",
            dependencies: ["VanChessOnline"]
        ),
    ]
)
