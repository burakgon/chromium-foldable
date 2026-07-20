#!/bin/bash

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT_UNDER_TEST="$REPO_ROOT/scripts/update-to-version.sh"
TEST_ROOT="$(mktemp -d)"

cleanup() {
    rm -rf "$TEST_ROOT"
}
trap cleanup EXIT

make_fixture() {
    local name="$1"
    local apply_status="$2"
    local fixture="$TEST_ROOT/$name"

    mkdir -p "$fixture/scripts" "$fixture/patches" "$fixture/chromium/src"
    cp "$SCRIPT_UNDER_TEST" "$fixture/scripts/update-to-version.sh"
    printf '1.0.0\n' > "$fixture/VERSION"
    printf 'old-commit\n' > "$fixture/CHROMIUM_COMMIT"
    printf 'fixture.patch\n' > "$fixture/patches/series"
    printf 'patch fixture\n' > "$fixture/patches/fixture.patch"

    git -C "$fixture/chromium/src" init -q
    git -C "$fixture/chromium/src" config user.name "Update Test"
    git -C "$fixture/chromium/src" config user.email "update-test@example.invalid"
    printf 'source\n' > "$fixture/chromium/src/source.txt"
    git -C "$fixture/chromium/src" add source.txt
    git -C "$fixture/chromium/src" commit -qm "Initial source"

    printf '%s\n' \
        '#!/bin/bash' \
        'set -e' \
        'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"' \
        'printf "new-commit\\n" > "$(dirname "$SCRIPT_DIR")/CHROMIUM_COMMIT"' \
        > "$fixture/scripts/fetch-chromium.sh"
    printf '%s\n' \
        '#!/bin/bash' \
        "exit $apply_status" \
        > "$fixture/scripts/apply-patches.sh"
    chmod +x "$fixture/scripts/fetch-chromium.sh" "$fixture/scripts/apply-patches.sh"

    printf '%s\n' "$fixture"
}

success_fixture="$(make_fixture success 0)"
"$success_fixture/scripts/update-to-version.sh" 2.0.0 >/dev/null
if [ "$(cat "$success_fixture/VERSION")" != "2.0.0" ]; then
    echo "Successful update did not persist the requested version" >&2
    exit 1
fi

failure_fixture="$(make_fixture failure 1)"
if "$failure_fixture/scripts/update-to-version.sh" 2.0.0 >/dev/null 2>&1; then
    echo "Expected a patch application failure to propagate from the update" >&2
    exit 1
fi
if [ ! -d "$failure_fixture/patches.backup."* ]; then
    echo "Expected the failed update to retain its patch backup" >&2
    exit 1
fi

echo "Version update tests passed."
