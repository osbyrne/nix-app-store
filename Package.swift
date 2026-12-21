// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NixAppStore",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "NixAppStoreCore", targets: ["NixAppStoreCore"]),
        .executable(name: "NixAppStore", targets: ["NixAppStoreApp"])
    ],
    targets: [
        .target(
            name: "NixAppStoreCore",
            path: "Sources/NixAppStoreCore"
        ),
        .executableTarget(
            name: "NixAppStoreApp",
            dependencies: ["NixAppStoreCore"],
            path: "Sources/NixAppStoreApp"
        ),
        .testTarget(
            name: "NixAppStoreCoreTests",
            dependencies: ["NixAppStoreCore"],
            path: "Tests/NixAppStoreCoreTests"
        )
    ]
)
