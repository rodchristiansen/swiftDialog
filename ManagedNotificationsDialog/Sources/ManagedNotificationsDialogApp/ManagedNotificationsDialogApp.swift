//
//  ManagedNotificationsDialogApp.swift
//  Managed Notifications Dialog
//
//  SwiftUI window for swiftDialog: its managed settings, preset test dialogs
//  with live output, and the dialog log.
//

import SwiftUI
#if UNIFIED_MANAGED_DIALOG
import UserNotifications
#endif

#if SWIFT_PACKAGE
import DialogCLI

@main
struct ManagedNotificationsDialogEntry {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-psn_") }
        // The same name whether it was started by Finder or found on PATH.
        let name = URL(fileURLWithPath: CommandLine.arguments[0]).lastPathComponent
        if arguments.isEmpty && name == DialogConstants.commandName {
            ManagedNotificationsDialogApp.main()
        } else {
            ManagedDialogCLI.run(arguments: arguments)
        }
    }
}

#endif

struct ManagedNotificationsDialogApp: App {
#if UNIFIED_MANAGED_DIALOG
    @NSApplicationDelegateAdaptor(ManagedNotificationDelegate.self) private var notificationDelegate
#endif
    @State private var runner = DialogRunner()

    var body: some Scene {
        WindowGroup {
            ManagedNotificationsContentView()
                .environment(runner)
                .frame(minWidth: 700, minHeight: 500)
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 850, height: 748)
    }
}


#if UNIFIED_MANAGED_DIALOG
/// Accepts actions for notifications the unified process delivered, including
/// when macOS opens the settings app to deliver a response after a cold start.
final class ManagedNotificationDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        defer { completionHandler() }
        guard response.notification.request.content.categoryIdentifier == "SD_NOTIFICATION" else { return }
        processNotification(response: response)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}
#endif
