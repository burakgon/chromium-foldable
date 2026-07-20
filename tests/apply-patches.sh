#!/bin/bash

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT_UNDER_TEST="$REPO_ROOT/scripts/apply-patches.sh"
TEST_ROOT="$(mktemp -d)"

cleanup() {
    rm -rf "$TEST_ROOT"
}
trap cleanup EXIT

make_fixture() {
    local name="$1"
    local fixture="$TEST_ROOT/$name"

    mkdir -p "$fixture/scripts" "$fixture/patches" "$fixture/chromium/src"
    cp "$SCRIPT_UNDER_TEST" "$fixture/scripts/apply-patches.sh"
    git -C "$fixture/chromium/src" init -q
    git -C "$fixture/chromium/src" config user.name "Patch Test"
    git -C "$fixture/chromium/src" config user.email "patch-test@example.invalid"
    printf 'before\n' > "$fixture/chromium/src/fixture.txt"
    git -C "$fixture/chromium/src" add fixture.txt
    git -C "$fixture/chromium/src" commit -qm "Initial fixture"

    printf '%s\n' "$fixture"
}

success_fixture="$(make_fixture success)"
printf 'after\n' > "$success_fixture/chromium/src/fixture.txt"
git -C "$success_fixture/chromium/src" diff > "$success_fixture/patches/good.patch"
git -C "$success_fixture/chromium/src" checkout -q -- fixture.txt
printf 'good.patch\n' > "$success_fixture/patches/series"
"$success_fixture/scripts/apply-patches.sh" >/dev/null
if [ "$(cat "$success_fixture/chromium/src/fixture.txt")" != "after" ]; then
    echo "Expected a valid patch to be applied" >&2
    exit 1
fi

missing_fixture="$(make_fixture missing)"
printf 'missing.patch\n' > "$missing_fixture/patches/series"
if "$missing_fixture/scripts/apply-patches.sh" >/dev/null 2>&1; then
    echo "Expected a missing patch to return a failure status" >&2
    exit 1
fi

invalid_fixture="$(make_fixture invalid)"
printf 'not a patch\n' > "$invalid_fixture/patches/bad.patch"
printf 'bad.patch\n' > "$invalid_fixture/patches/series"
if "$invalid_fixture/scripts/apply-patches.sh" >/dev/null 2>&1; then
    echo "Expected an invalid patch to return a failure status" >&2
    exit 1
fi

echo "Patch application tests passed."
