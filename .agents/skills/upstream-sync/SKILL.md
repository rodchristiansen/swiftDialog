---
name: upstream-sync
description: Update this fork from upstream swiftDialog. Use when pulling a new upstream release or feature into the fork, checking how far the fork is behind, resolving a conflict from an upstream merge, deciding whether a new upstream option needs work in the managed app, or cutting a fork release after a sync.
---

# Updating the fork from upstream swiftDialog

This fork packages swiftDialog as one managed app. It is kept easy to update:
almost everything the fork adds lives in paths upstream does not have, and
upstream's own files are left alone wherever possible.

Two rules come before everything else.

- **Nothing is ever pushed to, or opened on, the upstream repository.** No
  branch, tag, pull request or issue. Upstream is a remote this fork only
  fetches from. Every push and every pull request goes to the fork.
- **Upstream files are never deleted or rewritten.** The fork changes what it
  builds and ships. A target, source file or helper app the fork does not want
  simply stays out of the package.

## What the fork changes, and why

| Fork behaviour | Reason |
|---|---|
| One app, `/Applications/Utilities/Managed Notifications Dialog.app` | One bundle to install, sign, grant permissions to and remove |
| One executable, `Contents/MacOS/managednotificationsdialog`, lowercase | It is the window, the command and the renderer; one row in privacy settings |
| No `/usr/local/bin/dialog` link | Nothing sits between the command name and the real executable |
| `/etc/paths.d/dialog` names the app's `Contents/MacOS` | Puts the command on `PATH` without a link or wrapper |
| No `Dialog.app`, `Dialog Alert.app`, `Dialog Banner.app` or `dialogcli` shipped | The app renders every window and notification itself |
| Notifications are filed under `au.csiro.dialog.gui` | They are sent by the app, so notification settings and profiles name that id |
| macOS 15 and later only | The unified build needs it |
| Date versions, `YYYY.MM.DD.HHMM` | A release is identified by when it was cut; the upstream version is carried beside it |

Upgrading from an older build removes the old link and the old separate
`Dialog.app`. Icons, keys and other files in
`/Library/Application Support/Dialog` are left alone.

## Where things live

Fork-only paths. Upstream has none of these, so they never conflict:

| Path | What it holds |
|---|---|
| `ManagedNotificationsDialog/` | The managed app's window, its Makefile, tests and README |
| `ManagedNotificationsDialog/Package/Scripts/` | The package's `preinstall` and `postinstall` |
| `ManagedNotificationsDialog/Package/test-scripts.sh` | Runs the package scripts against scratch folders |
| `ManagedNotificationsDialog/Package/test-upstream-record.sh` | Proves a crafted upstream record is refused |
| `ManagedNotificationsDialog/Package/test-sync.sh` | Proves the helper's tag and ref gates hold |
| `Package.swift` | Lets the launcher build as a Swift package for the tests |
| `.github/workflows/` | The fork's test and release workflows |
| `.agents/upstream.json` | Which upstream release the fork contains |
| `.agents/skills/upstream-sync/` | This skill, `sync` and `upstream-record` |
| `AGENTS.md` | What the fork is, for agents and people |

Everything else is upstream's: `dialog/`, `dialogcli/`, `DialogNotifier/`,
`dialogTests/`, `dialogUITests/`, `dialog.xcodeproj/`, `docs/`, `examples/` and
the top-level `README.md`. Upstream's package scripts in
`dialog/Package/Scripts/` are not used by the fork's package.

## How one build becomes one executable

The fork builds upstream's `Dialog` Xcode target with one extra compiler flag,
`-DUNIFIED_MANAGED_DIALOG`. With that flag the target's entry point chooses a
role from its arguments: no arguments opens the managed window, `--render` runs
upstream's dialog renderer, and anything else is the command-line launcher,
which starts the same executable again with `--render`. The Makefile copies
that one binary and its resources into the managed bundle. The Xcode build
still compiles `dialogcli` and the two notifier apps as dependencies, but they
are not copied into the package.

## Upstream files the fork modifies

A merge can only conflict in these. Each entry says what the fork's change is
for, so a conflict can be resolved knowingly: keep upstream's new code, then
re-apply the fork's intent.

| File | What the fork's hunks do |
|---|---|
| `dialog.xcodeproj/project.pbxproj` | Adds the managed app's sources, `dialogcli.swift` and ArgumentParser to the `Dialog` target; sets the `DIALOG_RENDERER_TARGET` condition on it; moves `License.swift`'s path; adds a log test file |
| `dialog/dialogApp.swift` | The `@main` entry that chooses window, renderer or launcher; `dialogRendererArguments`, which drops the leading `--render`; keeps the app alive for a native notification it sends itself |
| `dialogcli/dialogcli.swift` | Under `UNIFIED_MANAGED_DIALOG`: the app is its own renderer, notification styles map to the app's banner and alert, a notification is opened as the signed-in user, and the launcher is callable as `ManagedDialogCLI`; also carries `DIALOG_AUTH_KEY` across `sudo` |
| `dialog/Functions/Notifications.swift` | Maps `banner` and `alert` to the app's own styles in the unified build; sends native notifications from the managed app without the deprecation warning |
| `dialog/Command Line/CLOptions.swift` | Three lines read `dialogRendererArguments` instead of `CommandLine.arguments` |
| `dialog/Command Line/ProcessCLOptions.swift` | Same substitution, three lines |
| `dialog/Functions/System.swift` | Same substitution, one line |
| `dialog/Command Line/HelpText.swift` | Help for notification styles in the unified build; says the authorisation key must come from a profile |
| `dialog/App Processing/AppVariables.swift` | One flag, `isManagedNativeNotificationMode` |
| `dialog/Functions/Preferences.swift` | The authorisation key is honoured only when a configuration profile sets it |
| `dialog/Functions/Log.swift` | Writes a managed log file as well as the unified log, with a root-only folder for root runs |
| `DialogNotifier/NotifierLog.swift` | The same managed log for the notifier apps |
| `dialog/Views/SolidColourView.swift` | Wraps a gradient in `AnyView` so it compiles on newer SDKs |
| `dialogTests/dialogTests.swift` | Tests for the authorisation key rules |
| `dialog/Package/Scripts/postinstall` | A log-folder block from earlier work; the fork's package no longer uses this file |
| `.gitignore` | Ignores `/.worktrees/` |

Ask `sync status` for the current list with line counts. If it shows a file
that is not in this table, add it here in the same pull request.

When changing fork behaviour, do not widen this list. Put new code in a
fork-only file. `ManagedNotificationsDialog/Sources/.../Services/DialogPreset.swift`
is already compiled into the `Dialog` target, so code added there is reachable
from the unified build without touching the project file. If an upstream file
must change, keep it to the smallest hunk inside an
`#if UNIFIED_MANAGED_DIALOG` block.

## Update procedure

The helper beside this skill does the mechanical steps. It refuses to run
unless `origin` is the fork named in `.agents/upstream.json`, adds the
`upstream` remote if it is missing, disables pushing to it, and never pushes
anything itself.

See where the fork stands: how far behind it is, the latest upstream tag, and
the upstream files the fork modifies.

```
.agents/skills/upstream-sync/sync status
```

Start a sync to an upstream release tag. This makes a worktree at
`.worktrees/upstream-<tag>` on a new branch `sync/upstream-<tag>` cut from
`origin/main`, attempts the merge without committing, and prints the files in
conflict.

```
.agents/skills/upstream-sync/sync start v3.2.0
```

Then, in that worktree:

1. Resolve each conflict using the table above. The usual spots:
   - `dialog.xcodeproj/project.pbxproj`: take both sides. Upstream adds its new
     files; the fork's added lines are the managed sources, `dialogcli.swift`
     in the `Dialog` target, ArgumentParser and the compilation condition. Open
     the project in Xcode afterwards to confirm it still loads.
   - `dialog/Command Line/CLOptions.swift`, `ProcessCLOptions.swift`,
     `System.swift`: take upstream's version, then replace
     `CommandLine.arguments` with `dialogRendererArguments` again wherever the
     arguments are read.
   - `dialog/Views/SolidColourView.swift`: take upstream's version; keep the
     `AnyView` wrapper only if the build still needs it.
   - `dialogcli/dialogcli.swift`, `dialog/dialogApp.swift`,
     `dialog/Functions/Notifications.swift`: keep upstream's new logic and
     re-apply the `#if UNIFIED_MANAGED_DIALOG` blocks around it.
2. Check whether the new upstream code needs work in the managed app, as the
   next section describes.
3. Update `.agents/upstream.json`: set `tag` to the upstream tag and `commit`
   to the full sha `sync start` printed.
4. Commit the merge.
5. Run the checks below on a build machine.
6. Push the branch to `origin` and open a pull request against the fork's
   `main`.

Open the pull request on the fork, naming the fork and its base explicitly so
it cannot land upstream. Replace the owner with your fork's.

```
gh pr create -R <owner>/swiftDialog --base main --head sync/upstream-v3.2.0
```

### Upstream tags in the fork

Each fork release names the upstream release it is built on, so that tag should
exist in the fork. An upstream tag reaches the fork only **after** the sync
pull request containing it has merged. A tag pushed earlier would make
unmerged code look like part of the fork.

The helper fetches upstream's tags into their own namespace,
`refs/upstream-tags/`, never into `refs/tags/`, and names every ref in full.
An upstream tag or branch called `main` or `origin/main` therefore cannot be
mistaken for the fork's branch. Do the same by hand: do not run
`git fetch upstream --tags`, which would mix upstream's tags into your own.

`sync status` lists upstream tags in groups: version tags whose commit is
already in `origin/main`, which may be pushed; version tags not merged yet,
which must not be; and tags that are not version tags, or that are shaped like
the fork's own release names, which are never pushed.
Push one tag from the first group by name, to `origin` only.

```
git push origin refs/upstream-tags/v3.2.0:refs/tags/v3.2.0
```

Never push all tags at once, and never push to `upstream`. Pushing an upstream
tag cannot start a fork release: the release workflow only runs for the fork's
own date-stamped tags and stops at its first step for anything else.

## Checks

Run these on a build machine, not on a desktop someone is using. Never launch
the app, show a dialog or send a notification on a desktop in use: the unit
tests and the checks below show nothing on screen, and anything that does must
run on a build machine.

The package scripts, against scratch folders. No root needed, and nothing on
the machine changes.

```
bash ManagedNotificationsDialog/Package/test-scripts.sh
```

The upstream record validation.

```
bash ManagedNotificationsDialog/Package/test-upstream-record.sh
```

The helper's own gates, against scratch repositories with no network.

```
bash ManagedNotificationsDialog/Package/test-sync.sh
```

The managed app's unit tests, from the `ManagedNotificationsDialog` folder.

```
swift test
```

The unified build, from the repository root.

```
xcodebuild -project dialog.xcodeproj -scheme "Dialog App Bundle" -configuration Release -derivedDataPath ./build-unified -arch arm64 CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO OTHER_SWIFT_FLAGS='$(inherited) -DUNIFIED_MANAGED_DIALOG' build
```

The bundle and its layout check, which fails if the bundle holds any executable
other than `managednotificationsdialog`, any nested app or a `Contents/Helpers`
folder.

```
make -C ManagedNotificationsDialog app layout RENDERER_APP="$PWD/build-unified/Build/Products/Release/Dialog.app"
```

## Does a new upstream feature need work in the managed app?

Most upstream features arrive for free, because the managed app's renderer is
upstream's `Dialog` target compiled into the same binary. A new dialog option,
view or window style works as soon as the merge builds. Look closer at these:

- **A new source file.** It must be in the `Dialog` target in the project
  file. Upstream's own change normally does that; check after resolving a
  project-file conflict.
- **Code that reads `CommandLine.arguments`.** In the unified build the
  renderer's arguments start after `--render`, so new argument parsing must
  read `dialogRendererArguments` or the option is silently missed.
- **A new notification style or a change to how notifications are routed.**
  `ManagedNotificationRouting.style` in `DialogPreset.swift` maps style names
  to the app's own banner and alert, and shows an unknown style as a banner.
  Add a new style there if the app should draw it differently, and add a test.
- **Anything that starts another executable or bundle**, such as a new helper
  app, a new use of `dialogcli`, or a path under `Contents/Helpers`. The fork
  ships none of them. Route the feature through the app's own executable, or
  leave it unsupported and say so in the fork's README.
- **A new hardcoded path** to `/usr/local/bin/dialog` or
  `/Library/Application Support/Dialog/Dialog.app`. Neither exists on a Mac
  with the fork installed.
- **A new preference or bundle-id check.** The managed app's bundle id is
  `au.csiro.dialog.gui`; upstream's is `au.csiro.dialog`.
- **A change to upstream's package scripts.** The fork's package uses its own
  scripts in `ManagedNotificationsDialog/Package/Scripts/`. Read upstream's
  change and copy across only what still applies.

Then test the feature on a build machine with the built app, and add a preset
to the managed app's Run tab only if it is worth exercising from the window.

## Cutting a release

A fork release is versioned by date and time, never semver. Take the version at
the moment of release, in local time.

```
date +%Y.%m.%d.%H%M
```

The tag is `v` followed by that version, for example `v2026.10.06.1522`. A
trial release uses `pilot-v` followed by the version, and is published as a
pre-release. The release is titled `swiftDialog` followed by the version.
Existing tags are never renamed or deleted.

Tag the merged commit on `main` and push that one tag to `origin`.

```
git tag v2026.10.06.1522 origin/main
```

```
git push origin refs/tags/v2026.10.06.1522
```

The release workflow then builds the unsigned package. What it guards:

- **Only fork release tags run.** The trigger matches the date pattern, and the
  first step fails for any other ref.
- **Only merged code is released.** The tagged commit must be reachable from
  the fork's default branch, or the workflow stops before building.
- **The upstream reference is valid.** `.agents/upstream.json` is read through
  `upstream-record`, which refuses a repository, tag or sha outside a strict
  pattern, so a crafted value cannot reach a shell, the Info.plist or the
  release notes.
- **Every release names its upstream.** The notes open with
  `Upstream: <repository> <tag> (<short sha>)`, and the app's Info.plist
  carries the tag as `UpstreamVersion`. `CFBundleShortVersionString` and
  `CFBundleVersion` stay date-based.
- **One executable.** `make layout` and a payload check fail on any executable
  other than `managednotificationsdialog`, any nested app, a `Contents/Helpers`
  folder or `dialogcli`.
- **Nothing outside the app.** The payload may hold only the app and
  `/etc/paths.d/dialog`, whose single line must be the app's `Contents/MacOS`.
- **The package scripts work.** `test-scripts.sh` runs before the package is
  built.

The package is unsigned. Sign and notarize it with your own Developer ID before
deploying it.
