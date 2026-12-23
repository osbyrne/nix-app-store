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
    dependencies: [
        .package(url: "https://github.com/osbyrne/mac-app-updater.git", revision: "82eda239751196b09e1117382311ead626fa555e")
    ],
    targets: [
        .target(
            name: "NixAppStoreCore",
            dependencies: [.product(name: "MacAppUpdater", package: "mac-app-updater")],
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
