//
//  DialogSettings.swift
//  Managed Notifications Dialog
//
//  What the Prefs tab shows: whether an authorisation key is set and whether a
//  configuration profile manages it, plus the installed dialog. The key's value
//  is never read into the window.
//

import Foundation

protocol PreferenceSource {
    /// True when the key has a value at any level dialog reads.
    func hasValue(forKey key: String) -> Bool
    /// True when a configuration profile manages the key.
    func isManaged(_ key: String) -> Bool
}

struct SystemPreferenceSource: PreferenceSource {
    let domain = DialogConstants.preferenceDomain as CFString

    func hasValue(forKey key: String) -> Bool {
        CFPreferencesCopyAppValue(key as CFString, domain) != nil
    }

    func isManaged(_ key: String) -> Bool {
        CFPreferencesAppValueIsForced(key as CFString, domain)
    }
}

enum AuthorisationKeyState: Equatable, Sendable {
    /// A configuration profile sets the key; dialog needs it on the command line
    /// or in DIALOG_AUTH_KEY.
    case managed(keyName: String)
    /// A key is set, but not by a configuration profile.
    case unmanaged(keyName: String)
    case notSet

    static func resolve(from source: PreferenceSource) -> AuthorisationKeyState {
        // dialog reads the first name that has a value; report that one.
        for name in DialogConstants.authorisationKeyNames where source.hasValue(forKey: name) {
            return source.isManaged(name) ? .managed(keyName: name) : .unmanaged(keyName: name)
        }
        if let name = DialogConstants.authorisationKeyNames.first(where: { source.isManaged($0) }) {
            return .managed(keyName: name)
        }
        return .notSet
    }

    var requiresKeyForRuns: Bool {
        if case .notSet = self { return false }
        return true
    }
}

struct InstalledDialog: Equatable, Sendable {
    let commandInstalled: Bool
    /// True when `/etc/paths.d/dialog` names this app's `Contents/MacOS` folder.
    let commandOnPath: Bool
    /// The app's own version. The app is the command and the renderer, so
    /// there is no other version to report.
    let appVersion: String?

    static func current(bundle: Bundle = .main, fileManager fm: FileManager = .default,
                        pathsFile: String = DialogConstants.pathsFile) -> InstalledDialog {
        return InstalledDialog(
            commandInstalled: fm.isExecutableFile(atPath: DialogConstants.commandPath(bundle: bundle)),
            commandOnPath: pathsFileNames(DialogConstants.commandDirectory(inApp: bundle.bundleURL), in: pathsFile),
            appVersion: version(of: bundle.infoDictionary)
        )
    }

    /// "2026.10.06 (1342)" from an Info.plist's short version and build number.
    static func version(of info: [String: Any]?) -> String? {
        guard let marketing = info?["CFBundleShortVersionString"] as? String else { return nil }
        guard let build = info?["CFBundleVersion"] as? String else { return marketing }
        return "\(marketing) (\(build))"
    }

    /// Whether the paths.d file at `pathsFile` has `directory` as one of its lines.
    static func pathsFileNames(_ directory: String, in pathsFile: String) -> Bool {
        guard let text = try? String(contentsOfFile: pathsFile, encoding: .utf8) else { return false }
        return text.split(whereSeparator: \.isNewline).contains { $0 == directory }
    }
}
