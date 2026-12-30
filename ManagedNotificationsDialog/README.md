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

The app holds that one executable and no other app. It shows every window and
every notification itself: `--notification` with no style is a native
notification sent by the app, `--style banner` and `--style alert` are the
app's own banner and alert, and any other style is shown as a banner. All of
them are filed under the app's bundle id, `au.csiro.dialog.gui`, so notification
settings and profiles name that id. There is no `Dialog.app`, `Dialog Alert.app`
or `Dialog Banner.app`, and the package is for macOS 15 and later.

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

Test:

```
swift test
```

The app is built from the Xcode project with `-DUNIFIED_MANAGED_DIALOG`, which
compiles the window, the command and the renderer into one binary:

```
xcodebuild -project ../dialog.xcodeproj -scheme "Dialog App Bundle" -configuration Release -derivedDataPath ../build-unified -arch arm64 CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO OTHER_SWIFT_FLAGS='$(inherited) -DUNIFIED_MANAGED_DIALOG' build
```

```
make app layout RENDERER_APP="$PWD/../build-unified/Build/Products/Release/Dialog.app"
```

`make app` leaves the bundle in `build/pkg-root`, where the release workflow
picks it up. Set `SIGNING_IDENTITY_APP` to sign it. `make layout` fails if the
bundle holds any executable other than `managednotificationsdialog`.

The package scripts are `Package/Scripts/preinstall` and `postinstall`.
This runs them against scratch folders and checks what they leave:

```
bash Package/test-scripts.sh
```
