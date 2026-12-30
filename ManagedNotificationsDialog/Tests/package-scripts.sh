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
source_scripts="$here/../../dialog/Package/Scripts"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

scripts="$work/scripts"
mkdir -p "$scripts"
cp "$source_scripts/preinstall" "$source_scripts/postinstall" "$scripts/"
printf 'receipt=au.csiro.dialogcli\nminimum=14\n' > "$scripts/variant"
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

# No install script creates a link or names the old command path as a target.
check "postinstall creates no link" bash -c '! grep -Eq "(^|[^a-z])ln( |$)" "$1"' _ "$scripts/postinstall"

if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "All package script checks passed"
