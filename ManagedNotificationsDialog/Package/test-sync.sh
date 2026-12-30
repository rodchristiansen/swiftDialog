#!/bin/bash
#
# Runs the upstream-sync helper against scratch repositories that stand in
# for upstream and the fork, and checks its gates:
#
#   - an upstream tag is listed as pushable only when its commit is already in
#     the fork's main;
#   - an upstream tag named like a branch ("main", "origin/main") can neither
#     pass that gate nor be merged;
#   - upstream's tags never land in refs/tags/ locally;
#   - nothing is pushed anywhere.
#
# Everything happens in a scratch folder. No network, and nothing outside the
# folder changes.

set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
kit="$here/../../.agents/skills/upstream-sync"
work=$(mktemp -d)
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
failures=0

check() {
  if "${@:2}" >/dev/null 2>&1; then
    echo "ok    $1"
  else
    echo "FAIL  $1"
    failures=$((failures + 1))
  fi
}
refuse() {
  if "${@:2}" >/dev/null 2>&1; then
    echo "FAIL  $1"
    failures=$((failures + 1))
  else
    echo "ok    $1"
  fi
}

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

# Upstream: release v1.0.0, then unmerged work tagged v1.1.0, plus tags named
# like the fork's branch that point at the unmerged commit.
mkdir -p "$work/example"
git init -q -b main "$work/seed"
echo one > "$work/seed/file.txt"
git -C "$work/seed" add file.txt
git -C "$work/seed" commit -q -m "first"
git -C "$work/seed" tag v1.0.0
# Upstream tags shaped like the fork's own release names, on a commit the fork
# already has. Being merged must not make them pushable.
git -C "$work/seed" tag v2026.10.06.1522
git -C "$work/seed" tag pilot-v2026.10.06.1522
released=$(git -C "$work/seed" rev-parse HEAD)
git clone -q --bare "$work/seed" "$work/example/fork.git"
git -C "$work/example/fork.git" tag -d v1.0.0 v2026.10.06.1522 pilot-v2026.10.06.1522 >/dev/null
echo two >> "$work/seed/file.txt"
git -C "$work/seed" commit -q -am "second"
git -C "$work/seed" tag v1.1.0
git -C "$work/seed" tag main
git -C "$work/seed" tag origin/main
git -C "$work/seed" tag "release-notes"
unmerged=$(git -C "$work/seed" rev-parse HEAD)
git clone -q --bare "$work/seed" "$work/example/upstream.git"

# The fork's checkout, with the kit and a record that names the scratch pair.
git clone -q "$work/example/fork.git" "$work/checkout"
cd "$work/checkout" || exit 1
git config "url.$work/example/upstream.git.insteadOf" "https://github.com/example/upstream.git"
mkdir -p .agents/skills/upstream-sync
cp "$kit/sync" "$kit/upstream-record" .agents/skills/upstream-sync/
cat > .agents/upstream.json <<JSON
{
  "fork": "example/fork",
  "repository": "example/upstream",
  "url": "https://github.com/example/upstream.git",
  "default_branch": "main",
  "tag": "v1.0.0",
  "commit": "$released"
}
JSON
echo "/.worktrees/" > .gitignore
git add -A
git commit -q -m "fork work"
git push -q origin main
sync=.agents/skills/upstream-sync/sync

status=$("$sync" status 2>&1)
status_rc=$?
check "status runs" test "$status_rc" = 0

section() {
  printf '%s\n' "$status" | awk -v start="$1" '$0 ~ start {on=1; next} on && /^[^ ]/ {on=0} on'
}
pushable=$(section "^Upstream tags already merged")
waiting=$(section "^Upstream tags not merged yet")
other=$(section "^Upstream tags that are not version tags")
check "the date-shaped upstream tags are on a merged commit" \
  git merge-base --is-ancestor refs/upstream-tags/v2026.10.06.1522 refs/remotes/origin/main
refuse "a merged upstream tag shaped like a fork release is never pushable" grep -q '2026.10.06.1522' <<<"$pushable"
check "a tag shaped like a fork release is reported as do not push" grep -q -x '  v2026.10.06.1522' <<<"$other"
check "a tag shaped like a fork pilot release is reported as do not push" grep -q -x '  pilot-v2026.10.06.1522' <<<"$other"

check "a tag already in the fork's main is pushable" grep -q -x '  v1.0.0' <<<"$pushable"
check "an unmerged tag is not pushable" grep -q -x '  v1.1.0' <<<"$waiting"
refuse "an unmerged tag is never listed as pushable" grep -q 'v1.1.0' <<<"$pushable"
refuse "a tag named main is never listed as pushable" grep -q -x '  main' <<<"$pushable"
refuse "a tag named origin/main is never listed as pushable" grep -q 'origin/main' <<<"$pushable"
check "a tag named main is reported as do not push" grep -q -x '  main' <<<"$other"
check "a tag named origin/main is reported as do not push" grep -q -x '  origin/main' <<<"$other"
check "a tag that is not a version is reported as do not push" grep -q -x '  release-notes' <<<"$other"
check "the fork is one commit behind" grep -q 'Behind:    1 commits' <<<"$status"
check "the latest upstream tag is the version tag" grep -q -x 'Latest upstream tag: v1.1.0' <<<"$status"

check "upstream tags are kept in their own namespace" git rev-parse -q --verify refs/upstream-tags/v1.1.0
check "no upstream tag landed in refs/tags" test -z "$(git tag -l)"
check "origin's branch still resolves to the fork's commit" \
  test "$(git rev-parse refs/remotes/origin/main)" = "$(git rev-parse HEAD)"
check "pushing to upstream is disabled" test "$(git remote get-url --push upstream)" = "no-push-to-upstream"

for name in main origin/main refs/heads/main release-notes v2026.10.06.1522 pilot-v2026.10.06.1522 "v1; touch $work/canary" "--help" ""; do
  refuse "start refuses [$name]" "$sync" start "$name"
done
refuse "start refuses a version upstream does not have" "$sync" start v9.9.9
check "no branch was made by a refused start" test -z "$(git branch --list 'sync/*')"

check "start merges a real upstream tag" "$sync" start v1.1.0
check "start made the sync branch" git rev-parse -q --verify refs/heads/sync/upstream-v1.1.0
check "the worktree is inside the checkout" test -d "$work/checkout/.worktrees/upstream-v1.1.0"
check "the merge brought the upstream commit in" \
  test "$(git -C .worktrees/upstream-v1.1.0 rev-parse -q --verify MERGE_HEAD)" = "$unmerged"

check "the fork repository received no upstream tag" test -z "$(git -C "$work/example/fork.git" tag -l)"
check "the fork repository received no sync branch" \
  test -z "$(git -C "$work/example/fork.git" branch --list 'sync/*')"
check "upstream was not written to" \
  test "$(git -C "$work/example/upstream.git" rev-parse refs/heads/main)" = "$unmerged"
refuse "nothing crafted was executed" test -e "$work/canary"

if [ "$failures" -gt 0 ]; then
  echo "--- status output"
  printf '%s\n' "$status"
  echo "$failures check(s) failed"
  exit 1
fi
echo "All sync helper checks passed"
