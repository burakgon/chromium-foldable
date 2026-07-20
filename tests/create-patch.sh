#!/bin/bash

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT_UNDER_TEST="$REPO_ROOT/scripts/create-patch.sh"
TEST_ROOT="$(mktemp -d)"

cleanup() {
    rm -rf "$TEST_ROOT"
}
trap cleanup EXIT

mkdir -p "$TEST_ROOT/scripts" "$TEST_ROOT/patches" "$TEST_ROOT/chromium/src"
cp "$SCRIPT_UNDER_TEST" "$TEST_ROOT/scripts/create-patch.sh"

git -C "$TEST_ROOT/chromium/src" init -q
git -C "$TEST_ROOT/chromium/src" config user.name "Patch Test"
git -C "$TEST_ROOT/chromium/src" config user.email "patch-test@example.invalid"
printf 'before\n' > "$TEST_ROOT/chromium/src/fixture.txt"
git -C "$TEST_ROOT/chromium/src" add fixture.txt
git -C "$TEST_ROOT/chromium/src" commit -qm "Initial fixture"
printf 'after\n' > "$TEST_ROOT/chromium/src/fixture.txt"

printf 'first patch\n' > "$TEST_ROOT/patches/0001-first.patch"
printf 'must not be overwritten\n' > "$TEST_ROOT/patches/0003-existing.patch"

"$TEST_ROOT/scripts/create-patch.sh" "New Patch" "Number after the highest patch" >/dev/null

if [ ! -f "$TEST_ROOT/patches/0004-new-patch.patch" ]; then
    echo "Expected a numbering gap to produce patch 0004" >&2
    exit 1
fi
if [ "$(cat "$TEST_ROOT/patches/0003-existing.patch")" != "must not be overwritten" ]; then
    echo "Existing patch 0003 was overwritten" >&2
    exit 1
fi
if ! grep -Fq -- 'Number after the highest patch' "$TEST_ROOT/patches/0004-new-patch.patch"; then
    echo "New patch is missing its description" >&2
    exit 1
fi

if "$TEST_ROOT/scripts/create-patch.sh" '!!!' >/dev/null 2>&1; then
    echo "Expected an empty sanitized patch name to be rejected" >&2
    exit 1
fi

git -C "$TEST_ROOT/chromium/src" checkout -q -- fixture.txt
printf 'staged\n' > "$TEST_ROOT/chromium/src/fixture.txt"
git -C "$TEST_ROOT/chromium/src" add fixture.txt
printf 'staged\nunstaged\n' > "$TEST_ROOT/chromium/src/fixture.txt"

"$TEST_ROOT/scripts/create-patch.sh" "Mixed State" "Include staged and unstaged changes" >/dev/null
mixed_patch="$TEST_ROOT/patches/0005-mixed-state.patch"

git -C "$TEST_ROOT/chromium/src" reset -q --hard HEAD
git -C "$TEST_ROOT/chromium/src" apply --check "$mixed_patch"
git -C "$TEST_ROOT/chromium/src" apply "$mixed_patch"
if [ "$(cat "$TEST_ROOT/chromium/src/fixture.txt")" != $'staged\nunstaged' ]; then
    echo "Patch did not preserve the final staged and unstaged file state" >&2
    exit 1
fi

echo "Patch creation tests passed."
