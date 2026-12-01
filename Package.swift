// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DialogLauncher",
    platforms: [.macOS(.v14)],
    products: [.library(name: "DialogCLI", targets: ["DialogCLI"])],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", exact: "1.6.2")
    ],
    targets: [
        .target(
            name: "DialogCLI",
            dependencies: [.product(name: "ArgumentParser", package: "swift-argument-parser")],
            path: "dialogcli",
            swiftSettings: [.define("MANAGED_DIALOG_LAUNCHER")]
        )
    ],
    swiftLanguageModes: [.v5]
)
