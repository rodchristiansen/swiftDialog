#!/bin/bash
#
# Checks that the upstream record is validated before it is used. The upstream
# tag reaches shells, ref names, the app's Info.plist and the release notes, so
# a crafted value must stop the build instead of running.
#
# Everything happens in a scratch folder. The canary file proves no value was
# ever executed.

set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
kit="$here/../../.agents/skills/upstream-sync"
tool="$kit/upstream-record"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
canary="$work/canary"
failures=0

bash -n "$tool" || failures=$((failures + 1))
bash -n "$kit/sync" || failures=$((failures + 1))

# Write a record with the given tag, repository and commit.
write_record() {
  cat > "$work/upstream.json" <<JSON
{
  "fork": "example/fork",
  "repository": "$2",
  "url": "https://github.com/$2.git",
  "default_branch": "main",
  "tag": "$1",
  "commit": "$3"
}
JSON
}

good_repo="swiftDialog/swiftDialog"
good_commit="b15bbe0fbf38feaf375c5fa67afff6968c867683"

expect_refused() {
  local label="$1"
  if "$tool" tag "$work/upstream.json" >/dev/null 2>&1; then
    echo "FAIL  accepted: $label"
    failures=$((failures + 1))
  else
    echo "ok    refused: $label"
  fi
}

expect_accepted() {
  local label="$1" want="$2" got
  got=$("$tool" tag "$work/upstream.json" 2>/dev/null) || got="<refused>"
  if [ "$got" = "$want" ]; then
    echo "ok    accepted: $label"
  else
    echo "FAIL  $label gave $got"
    failures=$((failures + 1))
  fi
}

for tag in v3.1.1 v3.1.1b1 v3.2.0b1 v3.0.0-MSA v3.0.0Preview1; do
  write_record "$tag" "$good_repo" "$good_commit"
  expect_accepted "tag $tag" "$tag"
done

# Tags that would run a command, break a plist command or escape a ref name.
bad_tags=(
  "v1; touch $canary"
  "v1 && touch $canary"
  "\$(touch $canary)"
  "\`touch $canary\`"
  "v1 with spaces"
  "v1'quote"
  "v1|touch $canary"
  "v1>$canary"
  "-v1"
  ".v1"
  "v1..2"
  "v1.lock"
  "v1/../../x"
  "v1:x"
  "v1~1"
  "v1^"
  "v1*"
  ""
  "v123456789012345678901234567890123456789012345678901234567890123456789"
)
for tag in "${bad_tags[@]}"; do
  write_record "$tag" "$good_repo" "$good_commit"
  expect_refused "tag [$tag]"
  if "$tool" --check-tag "$tag" >/dev/null 2>&1; then
    echo "FAIL  --check-tag accepted [$tag]"
    failures=$((failures + 1))
  fi
done

# A tag containing a double quote cannot be written through the JSON above
# without escaping, so write that record by hand.
printf '{\n  "fork": "example/fork",\n  "repository": "%s",\n  "url": "https://github.com/%s.git",\n  "default_branch": "main",\n  "tag": "v1\\"; touch %s; \\"",\n  "commit": "%s"\n}\n' \
  "$good_repo" "$good_repo" "$canary" "$good_commit" > "$work/upstream.json"
expect_refused 'tag with double quotes'

write_record v3.1.1 "swiftDialog/swiftDialog; touch $canary" "$good_commit"
expect_refused "repository with a command"
write_record v3.1.1 "swiftDialog" "$good_commit"
expect_refused "repository without an owner"
write_record v3.1.1 "example/fork" "$good_commit"
expect_refused "repository equal to the fork"
write_record v3.1.1 "$good_repo" "b15bbe0"
expect_refused "short commit"
write_record v3.1.1 "$good_repo" "\$(touch $canary)aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
expect_refused "commit with a command"

# The helper refuses a crafted tag argument before it reaches git.
for tag in "v1; touch $canary" "v1 x" "--upload-pack=touch $canary" "main" "sync/x"; do
  if (cd "$here" && "$kit/sync" start "$tag") >/dev/null 2>&1; then
    echo "FAIL  sync start accepted [$tag]"
    failures=$((failures + 1))
  else
    echo "ok    sync start refused [$tag]"
  fi
done

# The Makefile takes the tag from the tool into a shell variable and never
# expands it as recipe text.
if grep -n 'UPSTREAM_VERSION' "$here/../Makefile" >/dev/null; then
  echo "FAIL  the Makefile expands an upstream version variable"
  failures=$((failures + 1))
else
  echo "ok    the Makefile holds no make-expanded upstream tag"
fi

# The record in the repository itself passes.
if "$tool" tag >/dev/null; then
  echo "ok    the repository's own record is valid"
else
  echo "FAIL  the repository's own record was refused"
  failures=$((failures + 1))
fi

if [ -e "$canary" ]; then
  echo "FAIL  a crafted value was executed"
  failures=$((failures + 1))
else
  echo "ok    nothing was executed"
fi

if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "All upstream record checks passed"
