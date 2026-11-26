// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "VAAlert",
    platforms: [.iOS(.v15)],
    products: [.library(name: "VAAlert", targets: ["VAAlert"])],
    targets: [
        .target(name: "VAAlert", dependencies: ["VAAlertPlatform"]),
        .target(name: "VAAlertPlatform"),
        .testTarget(name: "VAAlertTests", dependencies: ["VAAlert"]),
    ],
    swiftLanguageModes: [.v6]
)
