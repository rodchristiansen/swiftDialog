//
//  dialogcli
//
//  Created by Bart E Reardon on 7/7/2025.
//

import Foundation
import SystemConfiguration
import ArgumentParser
import Darwin

// Struct to hold the result of running a command (stdout, stderr, and exit status)
struct CommandResult {
    let status: Int32
    let stdout: String
    let stderr: String
}

/// Returns the value of `--arg` from an argument list, or nil if absent / no value follows.
private func argValue(_ arg: String, in args: [String]) -> String? {
    guard let idx = args.firstIndex(of: arg), idx + 1 < args.count else { return nil }
    let value = args[idx + 1]
    return value.hasPrefix("-") ? nil : value
}

/// Returns true if `--flag` is present in an argument list.
private func argPresent(_ flag: String, in args: [String]) -> Bool {
    args.contains(flag)
}

#if UNIFIED_MANAGED_DIALOG && DIALOG_RENDERER_TARGET
func managedNotificationStyle(_ style: String) -> String {
    switch style {
    case "banner": return "pseudo-banner"
    case "alert": return "pseudo-alert"
    default: return style
    }
}
#endif

#if MANAGED_DIALOG_LAUNCHER || UNIFIED_MANAGED_DIALOG
public enum ManagedDialogCLI {
    public static func run(arguments: [String]) {
        DialogLauncher.main(arguments)
    }
}
#endif

#if !MANAGED_DIALOG_LAUNCHER && !DIALOG_RENDERER_TARGET
@main
#endif
struct DialogLauncher: ParsableCommand {
    static let process = Process()
    
    // Command-line option for specifying the path to the command file
    //@Option(name: .long, help: "Path to the command file")
    //var commandfile: String?
    
    // Used to create the `/usr/local/bin/dialog` symlink
    @Flag(help: .hidden)
    var link: Bool = false


    // Collects all remaining arguments passed to the command
    @Argument(parsing: .captureForPassthrough)
    var passthroughArgs: [String] = []

    // Main function to run the logic
    func run() throws {
        // Register signal handler
        signal(SIGINT) { _ in
            fputs(" Received SIGINT, exiting...\n", stderr)
            // kill the running process
            kill(DialogLauncher.process.processIdentifier, SIGTERM)
            Darwin.exit(40)
        }
        
        // get my process id
        let myPid = getpid()
        //fputs("my pid \(myPid)\n", stderr)

        // --- Notification routing ---
        // Explicit notification styles use the managed app's pseudo renderer
        // in the unified build, or the upstream helpers in the legacy build.
        let notificationStyle = argValue("--style", in: passthroughArgs)?.lowercased()
        if argPresent("--notification", in: passthroughArgs), let notificationStyle {
#if UNIFIED_MANAGED_DIALOG && DIALOG_RENDERER_TARGET
            let style = managedNotificationStyle(notificationStyle)
#else
            let style = notificationStyle
#endif

            // Pseudo notification styles are self-contained — launch the app
            // in the background and exit immediately. No need to capture output
            // or return codes; button actions are handled internally.
            if style.hasPrefix("pseudo") {
#if UNIFIED_MANAGED_DIALOG && DIALOG_RENDERER_TARGET
                let rendererBundle = enclosingAppBundle()
                let rendererRole = ["--render"]
#else
                let rendererBundle = findAppBundlePath()
                let rendererRole: [String] = []
#endif
                guard let appBundle = rendererBundle else {
                    fputs("ERROR: Could not locate app bundle\n", stderr)
                    throw ExitCode(255)
                }

                // Build args from passthrough args only — pseudo notifications are
                // self-contained and don't need --pid or --commandfile.
                let filteredPseudoArgs = passthroughArgs.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                let pseudoArgs = reorderArguments(filteredPseudoArgs)

                var openArgs = ["-n", "-g", appBundle.path, "--args"]
                openArgs.append(contentsOf: rendererRole + pseudoArgs)
#if UNIFIED_MANAGED_DIALOG && DIALOG_RENDERER_TARGET
                let result: CommandResult
                if getuid() == 0 {
                    let (user, uid) = getConsoleUserInfo()
                    guard uid != 0, user != "loginwindow", !user.isEmpty else {
                        fputs("ERROR: No logged-in user for a managed notification.\n", stderr)
                        throw ExitCode(1)
                    }
                    result = runAsUser(uid: uid, user: user, binary: "/usr/bin/open", args: openArgs)
                } else {
                    result = runCommand(binary: "/usr/bin/open", args: openArgs)
                }
                fputs(result.stderr, stderr)
                throw ExitCode(result.status)
#else
                launchInBackground(binary: "/usr/bin/open", args: openArgs)

                throw ExitCode(0)
#endif
            } else {

            let helperName: String
            switch style {
            case "alert":
                helperName = "Dialog Alert"
            default:
                helperName = "Dialog Banner"
            }

            // Remove --style and its value from args before forwarding — the helper
            // doesn't recognise the window-style argument.
            var notifierArgs = passthroughArgs
            if let styleIdx = notifierArgs.firstIndex(of: "--style") {
                notifierArgs.remove(at: styleIdx)
                if styleIdx < notifierArgs.count, !notifierArgs[styleIdx].hasPrefix("-") {
                    notifierArgs.remove(at: styleIdx)
                }
            }

            // Locate the helper relative to our own app bundle
            var helperBinary: String?
            if let appBundle = findAppBundlePath() {
                let candidate = "\(appBundle.path)/Contents/Helpers/\(helperName).app/Contents/MacOS/\(helperName)"
                if FileManager.default.fileExists(atPath: candidate) {
                    helperBinary = candidate
                } else {
                    fputs("ERROR: Helper not found at expected path: \(candidate)\n", stderr)
                }
            } else {
                fputs("ERROR: Could not locate app bundle from executable path: \(resolvedExecutablePath())\n", stderr)
            }

            guard let binary = helperBinary else {
                fputs("ERROR: Cannot find \(helperName) helper inside app bundle\n", stderr)
                throw ExitCode(255)
            }

            let result = runCommand(binary: binary, args: notifierArgs)
            fputs(result.stderr, stderr)
            throw ExitCode(result.status)
            } // end else (non-pseudo styles)
        }
        // --- End notification routing ---

        let defaultCommandFile = "/var/tmp/dialog.log"
        let renderer = windowRenderer(notification: argPresent("--notification", in: passthroughArgs))
        let dialogBinary = renderer.binary

        // --- Info-and-exit fast paths ---
        // Handle --version/--licence/--coffee here (all exit 0), producing byte-identical
        // output to the app, instead of launching it. --help takes precedence in the app,
        // so if it is present we fall through and let the app render help. --version also
        // falls through if the app's Info.plist can't be read, so we never print a drifting
        // fallback version.
        if !argPresent("--help", in: passthroughArgs) {
            if argPresent("--version", in: passthroughArgs),
               let version = dialogAppVersion(dialogBinary: dialogBinary) {
                print(version)
                throw ExitCode(0)
            }
            if argPresent("--licence", in: passthroughArgs) {
                print(licenseText)
                throw ExitCode(0)
            }
            if argPresent("--coffee", in: passthroughArgs) {
                print("If you like this app and want to buy me a coffee https://www.buymeacoffee.com/bartreardon")
                throw ExitCode(0)
            }
        }
        // --- End fast paths ---

        // Check if the dialog binary exists
        guard FileManager.default.fileExists(atPath: dialogBinary) else {
            fputs("ERROR: Cannot find swiftDialog binary at \(dialogBinary)\n", stderr)
            throw ExitCode(255)
        }
        
        if link {
#if MANAGED_DIALOG_LAUNCHER || UNIFIED_MANAGED_DIALOG
            // The Managed package installs no link. The command is on PATH
            // through /etc/paths.d/dialog, which names this bundle's MacOS folder.
            fputs("No link is created: /etc/paths.d/dialog puts managednotificationsdialog on PATH.\n", stdout)
            throw ExitCode(0)
#else
            // check if we are root
            if getuid() != 0 {
                fputs("ERROR: Must run as root to create symlink.\n", stderr)
                throw ExitCode(1)
            }
            
            // Standard bin path
            let localBinPath = "/usr/local/bin"
            
            // Ensure local bin directory exists
            if !FileManager.default.fileExists(atPath: localBinPath) {
                do {
                    try FileManager.default.createDirectory(atPath: localBinPath, withIntermediateDirectories: true, attributes: nil)
                } catch {
                    fputs("ERROR - could not create path at \(localBinPath)\n", stderr)
                    throw ExitCode(1)
                }
            }
            
            // create /usr/local/bin/dialog symlink
            let symlinkPath = URL(fileURLWithPath: "\(localBinPath)/dialog")
            // get path to self
            let pathToSelf = URL(fileURLWithPath: resolvedExecutablePath())
            
            if FileManager.default.fileExists(atPath: symlinkPath.path()) {
                try? FileManager.default.removeItem(atPath: symlinkPath.path())
            }
            do {
                try FileManager.default.createSymbolicLink(at: symlinkPath, withDestinationURL: pathToSelf)
                fputs("Created symlink to \(pathToSelf.path().replacingOccurrences(of: "%20", with: " ")) at \(symlinkPath.path().replacingOccurrences(of: "%20", with: " "))\n", stdout)
            } catch {
                fputs("Could not create symlink to \(pathToSelf.path().replacingOccurrences(of: "%20", with: " "))\n", stderr)
                fputs("Verify path at \(symlinkPath.path().replacingOccurrences(of: "%20", with: " ")) exists\n", stderr)
                throw ExitCode(1)
            }
            // exit as we don't want to continue launching
            throw ExitCode(0)
#endif
        }

        // loop through looking for the command file path
        var commandFilePath = defaultCommandFile
        var index = 0
        while index < passthroughArgs.count {
            if passthroughArgs[index] == "--commandfile" {
                // Next argument should be the path
                if index + 1 < passthroughArgs.count && !passthroughArgs[index + 1].hasPrefix("--") {
                    commandFilePath = passthroughArgs[index + 1]
                    break
                }
            }
            index+=1
        }

        // Check if commandfile is a symlink and abort if found
        if FileManager.default.destinationOfSymbolicLinkSafe(atPath: commandFilePath) != nil {
            fputs("ERROR: \(commandFilePath) is a symbolic link - aborting\n", stderr)
            throw ExitCode(1)
        }

        // Ensure the command file exists and is readable
        if !FileManager.default.fileExists(atPath: commandFilePath) {
            FileManager.default.createFile(atPath: commandFilePath, contents: nil)
        } else if !FileManager.default.isReadableFile(atPath: commandFilePath) {
            fputs("WARNING: \(commandFilePath) is not readable\n", stderr)
        }

        // Get the current user info (username and UID)
        let (user, userUID) = getConsoleUserInfo()

        // Check if --loginwindow flag is present
        let hasLoginwindowFlag = passthroughArgs.contains("--loginwindow")

        // Ensure the user is valid, unless using --loginwindow at the loginwindow (console user is root)
        guard (!user.isEmpty && userUID != 0) || hasLoginwindowFlag else {
            fputs("ERROR: Unable to determine current GUI user\n", stderr)
            throw ExitCode(1)
        }
        
        // Filter out empty arguments
        let filteredArgs = passthroughArgs.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        
        // Re-order arguments
        let reorderedArgs = renderer.arguments + ["--pid", "\(myPid)", "--commandfile", "\(commandFilePath)"]+reorderArguments(filteredArgs)

        // If at loginwindow (root user with --loginwindow flag), run Dialog directly as root
        if hasLoginwindowFlag && userUID == 0 {
            let result = runCommand(binary: dialogBinary, args: reorderedArgs)
            print(result.stdout, terminator: "")
            fputs(result.stderr, stderr)
            throw ExitCode(result.status)
        }

        // Run as root if necessary, otherwise directly run the binary
        if getuid() == 0 {
            // Check if the command file is readable by the user
            if !canUserReadFile(user: user, file: commandFilePath) {
                fputs("ERROR: \(commandFilePath) is not readable by user \(user)\n", stderr)
                throw ExitCode(1)
            }

            // Run as the specified user
            let result = runAsUser(uid: userUID, user: user, binary: dialogBinary, args: reorderedArgs)
            print(result.stdout, terminator: "")
            fputs(result.stderr, stderr)
            throw ExitCode(result.status)
        } else {
            // Run directly as the current user
            let result = runCommand(binary: dialogBinary, args: reorderedArgs)
            print(result.stdout, terminator: "")
            fputs(result.stderr, stderr)
            throw ExitCode(result.status)
        }
    }

    private func windowRenderer(notification: Bool) -> (binary: String, arguments: [String]) {
#if UNIFIED_MANAGED_DIALOG && DIALOG_RENDERER_TARGET
        // Explicit banner and alert styles have already routed to the managed
        // renderer above. The managed policy can migrate native
        // notifications without a style to the current executable.
        if !notification || useManagedNativeNotifications() {
            return (resolvedExecutablePath(), ["--render"])
        }
#endif
        if let bundle = findAppBundlePath() {
            let appName = bundle.deletingPathExtension().lastPathComponent
            return (bundle.appendingPathComponent("Contents/MacOS/\(appName)").path, [])
        }
        fputs("Could not locate app bundle.\n", stderr)
#if MANAGED_DIALOG_LAUNCHER || UNIFIED_MANAGED_DIALOG
        // Name the engine's place in the running bundle so the error that
        // follows says where it should have been.
        let enclosing = enclosingAppBundle() ?? URL(fileURLWithPath: resolvedExecutablePath())
        return (enclosing.appendingPathComponent("\(Self.engineSubpath)/Contents/MacOS/Dialog").path, [])
#else
        return ("/Library/Application Support/Dialog/Dialog.app/Contents/MacOS/Dialog", [])
#endif
    }

#if UNIFIED_MANAGED_DIALOG && DIALOG_RENDERER_TARGET
    private func useManagedNativeNotifications() -> Bool {
        let domain = "au.csiro.dialog" as CFString
        let setting = "UseManagedNativeNotifications" as CFString
        guard CFPreferencesAppValueIsForced(setting, domain) else { return false }
        return (CFPreferencesCopyAppValue(setting, domain) as? Bool) == true
    }
#endif

    // Helper function to get the current console user and UID
    func getConsoleUserInfo() -> (username: String, userID: UInt32) {
        var uid: uid_t = 0
        if let consoleUser = SCDynamicStoreCopyConsoleUser(nil, &uid, nil) as? String {
            return (consoleUser, uid)
        } else {
            return ("", 0)
        }
    }

    // Function to run a command as a different user using `launchctl`
    func runAsUser(uid: UInt32, user: String, binary: String, args: [String]) -> CommandResult {
        guard FileManager.default.fileExists(atPath: binary) else {
            return CommandResult(status: 255, stdout: "", stderr: "App path does not exist: \(binary)")
        }

        // Construct the arguments to run the command as the target user.
        // sudo resets the environment, so an authorisation key given in
        // DIALOG_AUTH_KEY is carried across by name; its value stays out of
        // the arguments, which every account can read.
        var commandArgs = ["asuser", "\(uid)", "sudo", "-H", "-u", user]
        if ProcessInfo.processInfo.environment["DIALOG_AUTH_KEY"] != nil {
            commandArgs.append("--preserve-env=DIALOG_AUTH_KEY")
        }
        commandArgs.append(binary)
        if !args.isEmpty {
            commandArgs.append(contentsOf: args)
        }

        // Run the command using `launchctl`
        return runCommand(binary: "/bin/launchctl", args: commandArgs)
    }

    // Function to execute the provided command with the specified arguments
    func runCommand(binary: String, args: [String]) -> CommandResult {
        let process = DialogLauncher.process
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = args

        // Set up pipes for stdout and stderr
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        var stdout: String = ""
        var stderrOutput: String = ""

        // Collect stderr output for the return value; callers are responsible for forwarding it.
        let stderrHandle = stderrPipe.fileHandleForReading
        stderrHandle.readabilityHandler = { handle in
            let data = handle.availableData
            if let line = String(data: data, encoding: .utf8), !line.isEmpty {
                stderrOutput += line
            }
        }

        do {
            // Start the process and capture stdout
            try process.run()

            let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            stdout = String(data: stdoutData, encoding: .utf8) ?? ""

            // Wait for the process to finish and disable the stderr stream
            process.waitUntilExit()
            stderrHandle.readabilityHandler = nil

            return CommandResult(status: process.terminationStatus, stdout: stdout, stderr: stderrOutput)
        } catch {
            // Handle failure to run the process
            stderrHandle.readabilityHandler = nil
            return CommandResult(status: 255, stdout: "", stderr: "Failed to run process: \(error)")
        }
    }

    // Fire-and-forget: launch a process without waiting for it to exit.
    func launchInBackground(binary: String, args: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = args
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            fputs("ERROR: Failed to launch background process: \(error)\n", stderr)
        }
    }

    // Reorder arguments such that flags without parameters go to the end
    // Needed to get around weird swiftui bug when compiled on macos 15+ and xcode 16+
    func reorderArguments(_ args: [String]) -> [String] {
        var reordered: [String] = []
        var flagsWithoutParams: [String] = []
        var index = 0

        while index < args.count {
            let arg = args[index]
            if arg.starts(with: "--") || arg.starts(with: "-") {
                if index + 1 >= args.count || args[index + 1].starts(with: "--") || args[index + 1].starts(with: "-") {
                    flagsWithoutParams.append(arg)
                    index += 1
                } else {
                    reordered.append(arg)
                    reordered.append(args[index + 1])
                    index += 2
                }
            } else {
                if !arg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && arg.count > 1 {
                    reordered.append(arg)
                    index += 1
                }
            }
        }

        reordered.append(contentsOf: flagsWithoutParams)
        return reordered
    }

    // Function to check if a user can read a specific file
    func canUserReadFile(user: String, file: String) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        task.arguments = ["-u", user, "test", "-r", file]
        do {
            try task.run()
        } catch {
            return false
        }
        task.waitUntilExit()
        return task.terminationStatus == 0
    }
    
    func resolvedExecutablePath() -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        var size = UInt32(buffer.count)
        _ = _NSGetExecutablePath(&buffer, &size)
        let rawPath = String(cString: buffer)
        return URL(fileURLWithPath: rawPath).resolvingSymlinksInPath().path
    }

    /// Reads the version string from the located Dialog.app's Info.plist, matching the
    /// app's getVersionString(): "CFBundleShortVersionString.CFBundleVersion" (or just the
    /// short version if the build key is absent). Returns nil if the plist or the
    /// short-version key can't be read, so the caller falls through to the app rather than
    /// printing a fallback that could drift from the real build.
    func dialogAppVersion(dialogBinary: String) -> String? {
        let infoPlist = URL(fileURLWithPath: dialogBinary)
            .deletingLastPathComponent()   // Contents/MacOS
            .deletingLastPathComponent()   // Contents
            .appendingPathComponent("Info.plist")
        guard let plist = NSDictionary(contentsOf: infoPlist),
              let shortVersion = plist["CFBundleShortVersionString"] as? String else {
            return nil
        }
        if let build = plist["CFBundleVersion"] as? String {
            return "\(shortVersion).\(build)"
        }
        return shortVersion
    }
    
    func findAppBundlePath() -> URL? {
#if MANAGED_DIALOG_LAUNCHER || UNIFIED_MANAGED_DIALOG
        // The Dialog engine and the notification helpers nested in it keep
        // their own bundle identities, and ship inside the running Managed app.
        guard let managed = enclosingAppBundle() else { return nil }
        let engine = managed.appendingPathComponent(Self.engineSubpath, isDirectory: true)
        return FileManager.default.fileExists(atPath: engine.path) ? engine : nil
#else
        return enclosingAppBundle()
#endif
    }

#if MANAGED_DIALOG_LAUNCHER || UNIFIED_MANAGED_DIALOG
    /// Where the Dialog engine sits inside the Managed app bundle.
    static let engineSubpath = "Contents/Helpers/Dialog.app"
#endif

    private func enclosingAppBundle() -> URL? {
        var current = URL(fileURLWithPath: resolvedExecutablePath())
        while current.path != "/" {
            if current.pathExtension == "app" {
                return current
            }
            current.deleteLastPathComponent()
        }
        return nil
    }
}

// Extension to FileManager to handle symbolic link safety checks
extension FileManager {
    func destinationOfSymbolicLinkSafe(atPath path: String) -> String? {
        var isSymlink = ObjCBool(false)
        guard fileExists(atPath: path, isDirectory: &isSymlink), isSymlink.boolValue else {
            return nil
        }
        return try? destinationOfSymbolicLink(atPath: path)
    }
}
