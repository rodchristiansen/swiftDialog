// swift-tools-version:6.0
import PackageDescription

// Managed Notifications Dialog: the Prefs / Run / Logs window for swiftDialog.
// The Managed app includes the CLI launcher. The renderer runs as the signed-in user.
let package = Package(
    name: "ManagedNotificationsDialog",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "managednotificationsdialog", targets: ["ManagedNotificationsDialogApp"])
    ],
    dependencies: [.package(name: "DialogLauncher", path: "..")],
    targets: [
        .executableTarget(
            name: "ManagedNotificationsDialogApp",
            dependencies: [.product(name: "DialogCLI", package: "DialogLauncher")],
            path: "Sources/ManagedNotificationsDialogApp"
        ),
        .testTarget(
            name: "ManagedNotificationsDialogTests",
            dependencies: ["ManagedNotificationsDialogApp"],
            path: "Tests/ManagedNotificationsDialogTests"
        )
    ]
)
