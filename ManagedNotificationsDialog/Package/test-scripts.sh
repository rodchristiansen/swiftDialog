#!/bin/bash
#
# Runs the package's postinstall against scratch target roots and checks the
# install layout: /etc/paths.d/dialog is written, the /usr/local/bin/dialog
# link and the separate Dialog.app older builds left are removed, and nothing
# else in the Dialog support folder or /usr/local/bin is touched.
#
# The scripts only ever see the scratch root, so this needs no root and
# changes nothing on the Mac it runs on.

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
source_scripts="$here/Scripts"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

scripts="$work/scripts"
mkdir -p "$scripts"
cp "$source_scripts/preinstall" "$source_scripts/postinstall" "$scripts/"
bash -n "$scripts/preinstall"
bash -n "$scripts/postinstall"

app="/Applications/Utilities/Managed Notifications Dialog.app"
old_bundle="/Library/Application Support/Dialog/Dialog.app"
failures=0

check() {
  if "${@:2}"; then
    echo "ok    $1"
  else
    echo "FAIL  $1"
    failures=$((failures + 1))
  fi
}
absent() { [ ! -e "$1" ] && [ ! -L "$1" ]; }

# A scratch root as an older build left it. $2 says what sits at
# /usr/local/bin/dialog.
new_root() {
  local root="$work/$1"
  local support="$root/Library/Application Support/Dialog"
  mkdir -p "$root/usr/local/bin" "$root$app/Contents/MacOS" \
    "$support/Dialog.app/Contents/MacOS" "$support/Dialog.app/Contents/Helpers/Dialog Alert.app" \
    "$support/Dialog.localized/Dialog.app/Contents" "$support/Dialog.localized/.localized" \
    "$support/icons"
  : > "$support/Dialog.app/Contents/MacOS/Dialog"
  : > "$support/Dialog.png"
  : > "$support/icons/custom.png"
  echo "kept" > "$support/auth.key"
  echo "kept" > "$root/usr/local/bin/othertool"
  case "$2" in
    app-link) ln -s "$app/Contents/MacOS/managednotificationsdialog" "$root/usr/local/bin/dialog" ;;
    engine-link) ln -s "$old_bundle/Contents/MacOS/dialogcli" "$root/usr/local/bin/dialog" ;;
    wrapper) printf '#!/bin/zsh\n"%s/Contents/MacOS/Dialog" "$@"\n' "$old_bundle" > "$root/usr/local/bin/dialog" ;;
    foreign-link) ln -s /opt/other/bin/dialog "$root/usr/local/bin/dialog" ;;
    foreign-file) printf '#!/bin/sh\necho another dialog\n' > "$root/usr/local/bin/dialog" ;;
    none) ;;
  esac
  echo "$root"
}

run_postinstall() {
  "$scripts/postinstall" pkg "$work" "$1" > "$1.log" 2>&1
}

for case in app-link engine-link wrapper none; do
  root=$(new_root "$case" "$case")
  support="$root/Library/Application Support/Dialog"
  check "$case: postinstall exits 0" run_postinstall "$root"
  check "$case: paths.d names the app's MacOS folder" \
    test "$(cat "$root/etc/paths.d/dialog")" = "$app/Contents/MacOS"
  check "$case: paths.d is a single line" test "$(wc -l < "$root/etc/paths.d/dialog" | tr -d ' ')" = 1
  check "$case: /usr/local/bin/dialog is gone" absent "$root/usr/local/bin/dialog"
  check "$case: old Dialog.app is gone" absent "$support/Dialog.app"
  check "$case: Dialog.localized is gone" absent "$support/Dialog.localized"
  check "$case: Dialog.png survives" test -f "$support/Dialog.png"
  check "$case: icons survive" test -f "$support/icons/custom.png"
  check "$case: other support files survive" test "$(cat "$support/auth.key")" = kept
  check "$case: other commands in /usr/local/bin survive" test -f "$root/usr/local/bin/othertool"
  check "$case: the app is untouched" test -d "$root$app/Contents/MacOS"
done

# A `dialog` this package did not install stays.
root=$(new_root foreign-link foreign-link)
check "foreign-link: postinstall exits 0" run_postinstall "$root"
check "foreign-link: someone else's link stays" test -L "$root/usr/local/bin/dialog"
root=$(new_root foreign-file foreign-file)
check "foreign-file: postinstall exits 0" run_postinstall "$root"
check "foreign-file: someone else's file stays" test -f "$root/usr/local/bin/dialog"

# Extra content in Dialog.localized keeps the folder; a second run is harmless.
root=$(new_root localized-extra none)
support="$root/Library/Application Support/Dialog"
echo "kept" > "$support/Dialog.localized/notes.txt"
check "localized-extra: postinstall exits 0" run_postinstall "$root"
check "localized-extra: its Dialog.app is gone" absent "$support/Dialog.localized/Dialog.app"
check "localized-extra: unknown content survives" test -f "$support/Dialog.localized/notes.txt"
check "localized-extra: second run exits 0" run_postinstall "$root"
check "localized-extra: paths.d still correct" \
  test "$(cat "$root/etc/paths.d/dialog")" = "$app/Contents/MacOS"

# A support folder that is a symlink is not followed.
root=$(new_root symlinked-support none)
mv "$root/Library/Application Support/Dialog" "$root/elsewhere"
ln -s "$root/elsewhere" "$root/Library/Application Support/Dialog"
check "symlinked-support: postinstall exits 0" run_postinstall "$root"
check "symlinked-support: nothing behind the link is removed" test -d "$root/elsewhere/Dialog.app"

# A link planted at the paths.d entry's name is replaced, not written through.
root=$(new_root planted-entry none)
mkdir -p "$root/etc/paths.d"
echo "untouched" > "$root/victim"
ln -s "$root/victim" "$root/etc/paths.d/dialog"
check "planted-entry: postinstall exits 0" run_postinstall "$root"
check "planted-entry: the link's target is not written" test "$(cat "$root/victim")" = untouched
check "planted-entry: the entry is now a plain file" bash -c '[ -f "$1" ] && [ ! -L "$1" ]' _ "$root/etc/paths.d/dialog"
check "planted-entry: paths.d names the app's MacOS folder" \
  test "$(cat "$root/etc/paths.d/dialog")" = "$app/Contents/MacOS"
check "planted-entry: no temporary file is left" test "$(ls -A "$root/etc/paths.d")" = dialog

# A paths.d that is itself a link is refused, and nothing is written behind it.
root=$(new_root planted-folder none)
mkdir -p "$root/etc" "$root/elsewhere-paths"
ln -s "$root/elsewhere-paths" "$root/etc/paths.d"
refuse_run() { ! run_postinstall "$1"; }
check "planted-folder: postinstall refuses" refuse_run "$root"
check "planted-folder: nothing is written behind the link" test -z "$(ls -A "$root/elsewhere-paths")"

# An etc that is a link to somewhere other than private/etc is refused.
root=$(new_root planted-etc none)
mkdir -p "$root/other-etc/paths.d"
ln -s other-etc "$root/etc"
check "planted-etc: postinstall refuses" refuse_run "$root"
check "planted-etc: nothing is written behind the link" test -z "$(ls -A "$root/other-etc/paths.d")"

# The layout a real Mac has: etc is the system's link to private/etc.
root=$(new_root system-etc none)
mkdir -p "$root/private/etc"
ln -s private/etc "$root/etc"
check "system-etc: postinstall exits 0" run_postinstall "$root"
check "system-etc: the file is written in the real folder" \
  test "$(cat "$root/private/etc/paths.d/dialog")" = "$app/Contents/MacOS"
check "system-etc: it reads the same through /etc" \
  test "$(cat "$root/etc/paths.d/dialog")" = "$app/Contents/MacOS"

# The gate is macOS 15, and no install script creates a link.
check "preinstall requires macOS 15" grep -q -x 'minimum=15' "$scripts/preinstall"
check "postinstall creates no link" bash -c '! grep -Eq "(^|[^a-z])ln( |$)" "$1"' _ "$scripts/postinstall"

if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "All package script checks passed"
