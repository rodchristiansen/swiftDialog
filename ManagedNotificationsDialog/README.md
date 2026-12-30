# Managed Notifications Dialog

A Prefs / Run / Logs window for swiftDialog, installed as
`/Applications/Utilities/Managed Notifications Dialog.app`. Its one executable,
`Contents/MacOS/managednotificationsdialog`, is also the dialog command: run
with no arguments it opens the window, and given dialog's arguments it shows the
dialog.

## Install layout

The package installs the app and one more file, and nothing else:

| Path | What it is |
|---|---|
| `/Applications/Utilities/Managed Notifications Dialog.app` | The app, the command and everything they need |
| `/etc/paths.d/dialog` | One line, the app's `Contents/MacOS` folder, which puts `managednotificationsdialog` on `PATH` |

There is no `/usr/local/bin/dialog` link and no separate `Dialog.app`. A shell
opened after the install finds the command by name:

```
managednotificationsdialog --title "Hello" --message "It works"
```

A script that runs before a login shell reads `/etc/paths.d`, such as a
LaunchDaemon or an installer script, calls the executable by its full path:

```
"/Applications/Utilities/Managed Notifications Dialog.app/Contents/MacOS/managednotificationsdialog" --title "Hello" --message "It works"
```

The Dialog engine is nested at `Contents/Helpers/Dialog.app`, with its
`Dialog Alert.app` and `Dialog Banner.app` helpers inside it. They stay separate
bundles because macOS files a notification under the bundle that sent it:
notification settings and profiles written for `au.csiro.dialog`,
`au.csiro.dialog.notifier.alert` and `au.csiro.dialog.notifier.banner` keep
applying. The app finds them relative to its own bundle.

Upgrading from an older build removes what it left outside the app: the
`/usr/local/bin/dialog` link (or the wrapper script before it) and
`/Library/Application Support/Dialog/Dialog.app`. A `dialog` in `/usr/local/bin`
that this package did not install is left alone, and so is everything else in
`/Library/Application Support/Dialog`, such as `Dialog.png` and `icons`.

- **Prefs** shows whether an authorisation key is set for `au.csiro.dialog` and
  whether a configuration profile manages it, plus the command, whether
  `/etc/paths.d/dialog` puts it on `PATH`, and where it logs. The key's value is never shown. dialog has no other machine
  settings, so the tab is read-only.
- **Run** shows one of three preset test dialogs (info, progress, alert) and
  streams what `dialog` prints. When the Mac requires the authorisation key,
  the window asks for it and passes it to that one run through
  `DIALOG_AUTH_KEY`, never on the command line, and does not keep it.
- **Logs** lists dialog's daily logs as root, under
  `/Library/Managed Notifications/logs/<date>/dialog.log`, and as the signed-in
  user, under `~/Library/Logs/Managed Notifications/<date>/dialog.log`, each
  under its own heading.

The window runs `dialog` as the signed-in user, which is how dialog always runs
its windows, so nothing privileged is installed for it.

Build and test:

```
swift test
```

```
make app
```

`make app` leaves the bundle in `build/pkg-root`, where the release workflow
picks it up. Set `ENGINE_APP` to a built `Dialog.app` to nest the engine, and
`SIGNING_IDENTITY_APP` to sign the bundle. `make layout` checks the result.

The package scripts are `dialog/Package/Scripts/preinstall` and `postinstall`.
This runs them against scratch folders and checks what they leave:

```
bash Tests/package-scripts.sh
```
