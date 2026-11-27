#!/bin/sh
# Build UMK and run the existing integration test suite.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TARGET=${1:-all}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

usage() {
    cat <<'EOF'
Usage: scripts/test.sh [wand|legacy|all]

Targets:
  wand     Build umk.w and run tests/run.sh.
  legacy   Build legacy/umk.c and run tests/run.sh.
  all      Build both variants and run the suite for each.

Environment is passed through to scripts/build.sh.
EOF
}

run_suite() {
    label=$1
    bin=$2

    printf '== %s ==\n' "$label"
    "$bin" --version >/dev/null
    "$ROOT/tests/run.sh" "$bin"
}

case "$TARGET" in
    wand)
        BIN=$("$ROOT/scripts/build.sh" wand "$TMP/umk-wand")
        run_suite Wand "$BIN"
        ;;
    legacy)
        BIN=$("$ROOT/scripts/build.sh" legacy "$TMP/umk-legacy")
        run_suite Legacy "$BIN"
        ;;
    all)
        WAND_BIN=$("$ROOT/scripts/build.sh" wand "$TMP/umk-wand")
        LEGACY_BIN=$("$ROOT/scripts/build.sh" legacy "$TMP/umk-legacy")
        run_suite Wand "$WAND_BIN"
        run_suite Legacy "$LEGACY_BIN"
        ;;
    -h|--help)
        usage
        exit 0
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac
