# swiftDialog, managed fork

This is a fork of [swiftDialog](https://github.com/swiftDialog/swiftDialog). It
packages swiftDialog as one managed app,
`/Applications/Utilities/Managed Notifications Dialog.app`, whose single
executable `Contents/MacOS/managednotificationsdialog` is the window, the
command and the renderer. The package installs that app and
`/etc/paths.d/dialog`, and nothing else: no `/usr/local/bin/dialog` link and no
separate `Dialog.app` or helper apps.

- Fork-only work lives in `ManagedNotificationsDialog/`, `.github/workflows/`
  and `.agents/`. Everything else is upstream's and is never deleted or
  rewritten; the fork only chooses what it builds and ships.
- Nothing is ever pushed to, or opened on, the upstream repository. Pull
  requests go to this fork's `main`.
- Releases are versioned by date, `YYYY.MM.DD.HHMM`, and each names the
  upstream release it is built on, recorded in `.agents/upstream.json`.
- Builds and tests run on a build machine. Never launch the app or show a
  dialog on a desktop someone is using.

To update the fork from upstream, resolve a sync conflict or cut a release,
follow the `upstream-sync` skill in `.agents/skills/upstream-sync/SKILL.md`.
The layout, build and package details are in `ManagedNotificationsDialog/README.md`.
