//
//  SettingsView.swift
//  Managed Notifications Dialog
//
//  Prefs tab: centred app header, then dialog's machine settings in cards.
//  dialog's only machine setting is the authorisation key, which a
//  configuration profile manages, so this tab is read-only. When a profile
//  sets it, one banner under the header says so, in the manner of System
//  Settings, instead of a caption on the field.
//

import SwiftUI

struct SettingsView: View {
    @State private var keyState: AuthorisationKeyState = .notSet
    @State private var installed = InstalledDialog(commandInstalled: false, commandOnPath: false, appVersion: nil)

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                appInfoHeader

                if case .managed = keyState {
                    ProfileManagedBanner()
                }

                Divider()

                HStack(alignment: .top, spacing: 20) {
                    VStack(spacing: 16) {
                        authorisationSection
                    }
                    .frame(maxWidth: .infinity, alignment: .top)

                    VStack(spacing: 16) {
                        installSection
                        loggingSection
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }

                Divider()

                footer
            }
            .padding()
        }
        .onAppear {
            refresh()
            // Start with nothing focused so no link draws a focus ring at
            // launch; Tab still moves focus to the links as usual.
            DispatchQueue.main.async { NSApp.keyWindow?.makeFirstResponder(nil) }
        }
    }

    private func refresh() {
        keyState = AuthorisationKeyState.resolve(from: SystemPreferenceSource())
        installed = InstalledDialog.current()
    }

    // MARK: - App Info Header

    @ViewBuilder
    private var appInfoHeader: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 72, height: 72)

            Text("Managed Notifications Dialog")
                .font(.largeTitle.bold())

            Text("Shows managed dialogs, notifications and progress windows to the people using this Mac.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    // MARK: - Footer

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let marketing = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "v\(marketing) (\(build))"
    }

    @ViewBuilder
    private var footer: some View {
        HStack(spacing: 12) {
            Text(versionText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            Link("Documentation", destination: URL(string: "https://github.com/rodchristiansen/swiftDialog#readme")!)
                .font(.caption)
            Link("Report Issue", destination: URL(string: "https://github.com/swiftDialog/swiftDialog/issues")!)
                .font(.caption)
            Spacer()
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var authorisationSection: some View {
        card("Authorisation", systemImage: "key") {
            VStack(alignment: .leading, spacing: 2) {
                Text("Authorisation key")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                switch keyState {
                case .managed(let name):
                    Text("Set (\(name)); dialog shows nothing unless the caller supplies the key.")
                        .foregroundStyle(.secondary)
                case .unmanaged(let name):
                    Text("Set outside a configuration profile (\(name)).")
                        .foregroundStyle(.orange)
                case .notSet:
                    Text("Not set; any process can show a dialog.")
                }
            }
            Text("Only a configuration profile for \(DialogConstants.preferenceDomain) should set the key. Its value is never shown here.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var installSection: some View {
        card("Installed", systemImage: "shippingbox") {
            infoRow("Command", installed.commandInstalled ? DialogConstants.commandName : "Not installed",
                    warn: !installed.commandInstalled)
            infoRow("On PATH", installed.commandOnPath ? DialogConstants.pathsFile : "Not set by \(DialogConstants.pathsFile)",
                    warn: !installed.commandOnPath)
            infoRow("Dialog engine version", installed.appVersion ?? "Not installed", warn: installed.appVersion == nil)
        }
    }

    @ViewBuilder
    private var loggingSection: some View {
        card("Logging", systemImage: "doc.text") {
            infoRow("Root log", DialogConstants.sharedLogsDirectory + "/<date>/dialog.log")
            infoRow("User log", "~/" + DialogConstants.userLogsSubpath + "/<date>/dialog.log")
            Text("Debug lines reach the log only when dialog runs with --verbose or --debug.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Building Blocks

    @ViewBuilder
    private func card<Content: View>(
        _ title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
        } label: {
            Label(title, systemImage: systemImage)
                .font(.headline)
        }
    }

    @ViewBuilder
    private func infoRow(_ label: String, _ value: String, warn: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .textSelection(.enabled)
                .foregroundStyle(warn ? .orange : .primary)
        }
    }
}

/// One line at the top of Prefs, in the manner of System Settings' "This
/// setting has been configured by a profile." Shown only when a profile
/// forces one of dialog's keys.
struct ProfileManagedBanner: View {
    var body: some View {
        Label("Settings shown in gray have been configured by a profile.", systemImage: "lock.fill")
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .accessibilityElement(children: .combine)
    }
}
