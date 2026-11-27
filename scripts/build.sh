#!/bin/sh
# Build UMK from either the Wand source or the preserved legacy C source.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MODE=${1:-wand}
OUT=${2:-}

usage() {
    cat <<'EOF'
Usage: scripts/build.sh [wand|legacy] [output]

Modes:
  wand     Build umk.w with wand2c. Default output: ./umk
  legacy   Build legacy/umk.c with cc. Default output: ./umk-legacy

Environment:
  WAND2C   Wand compiler command for the wand mode. Default: wand2c
  CC       C compiler for the legacy mode. Default: cc
  CFLAGS   Extra flags for the legacy mode.
EOF
}

case "$MODE" in
    wand)
        WAND2C=${WAND2C:-wand2c}
        OUT=${OUT:-$ROOT/umk}
        "$WAND2C" "$ROOT/umk.w" -o "$OUT" 1>&2
        ;;
    legacy)
        CC=${CC:-cc}
        CFLAGS="${CFLAGS:--O2 -std=c11 -D_POSIX_C_SOURCE=200809L -D_XOPEN_SOURCE=700}"
        OUT=${OUT:-$ROOT/umk-legacy}
        # Word splitting is intentional: CFLAGS is a flag list.
        # shellcheck disable=SC2086
        $CC $CFLAGS "$ROOT/legacy/umk.c" -o "$OUT"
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

chmod +x "$OUT"
printf '%s\n' "$OUT"
