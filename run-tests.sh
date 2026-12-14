#!/usr/bin/env bash
# Runs the noonoo-crush checks: capability audit (exactly
# process.exec), crush-test suite against a real noonoo binary,
# CLI checks, crush-pkg check.
# Expects a crush 0.13.0 toolchain (or set CRUSH_BIN), a crush-test
# checkout (or set CRUSH_TEST_SRC), and a noonoo binary (set
# NOONOO_BIN; default ~/workspace/noonoo/target/debug/noonoo).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
CRUSH_BIN="${CRUSH_BIN:-$HOME/workspace/crush-bin/crush-0.13.0-x86_64-unknown-linux-gnu}"
CRUSH_RUN="${CRUSH_RUN:-$CRUSH_BIN/crush-run}"
CRUSH_PKG="${CRUSH_PKG:-$CRUSH_BIN/crush-pkg}"
CRUSH_TEST_SRC="${CRUSH_TEST_SRC:-$HOME/workspace/crush-test/src}"
NOONOO_BIN="${NOONOO_BIN:-$HOME/workspace/noonoo/target/debug/noonoo}"

fail() { echo "FAIL: $*" >&2; exit 1; }

if [ ! -x "$NOONOO_BIN" ]; then
    echo "SKIP-FAIL: noonoo binary not found at $NOONOO_BIN" >&2
    echo "Build nixpt/noonoo or set NOONOO_BIN. A bridge gate must not pass vacuously." >&2
    exit 1
fi
echo "noonoo binary: $NOONOO_BIN ($("$NOONOO_BIN" --version))"

echo ""
echo "=== 1. Capability audit: exactly process.exec ==="
# Audited through the CLI entry: caps analysis of the library file
# alone sees no reachable main and reports no grants (0.13.0
# entry-file artifact, same as runes-crush).
CAPS_OUT="$("$CRUSH_RUN" caps -L "$ROOT/src" "$ROOT/src/cli.crush")"
echo "$CAPS_OUT"
echo "$CAPS_OUT" | grep -qF -- "--process: process.exec" \
    || fail "cli.crush must need exactly the --process grant"
GRANTS="$(echo "$CAPS_OUT" | grep -cE "^[[:space:]]+--" || true)"
[ "$GRANTS" = "1" ] || fail "cli.crush must list exactly one grant flag, got $GRANTS"
echo "OK: exactly --process (process.exec), nothing else"

echo ""
echo "=== 2. Running tests/test_noonoo.crush (powered by crush-test) ==="
"$CRUSH_RUN" run --process -L "$ROOT/src" -L "$CRUSH_TEST_SRC" --max-steps 50000000 \
    "$ROOT/tests/test_noonoo.crush" -- "$NOONOO_BIN" < /dev/null

echo ""
echo "=== 3. CLI checks ==="
OUT="$(printf '<div><p>hi</p></div>' | "$CRUSH_RUN" run --process -L "$ROOT/src" \
    "$ROOT/src/cli.crush" -- tree --bin "$NOONOO_BIN")"
echo "$OUT" | grep -qF '"kind":"document"' || fail "cli tree must print document JSON"
echo "OK: cli tree"

OUT="$(printf '<p>hi</p>' | "$CRUSH_RUN" run --process -L "$ROOT/src" \
    "$ROOT/src/cli.crush" -- svg --bin "$NOONOO_BIN")"
echo "$OUT" | grep -qF '<svg' || fail "cli svg must print an SVG document"
echo "OK: cli svg"

OUT="$("$CRUSH_RUN" run --process -L "$ROOT/src" \
    "$ROOT/src/cli.crush" -- version --bin "$NOONOO_BIN" < /dev/null)"
echo "$OUT" | grep -qF 'noonoo ' || fail "cli version must print the version"
echo "OK: cli version ($OUT)"

if printf '<p>hi</p>' | "$CRUSH_RUN" run --process -L "$ROOT/src" \
    "$ROOT/src/cli.crush" -- tree --bin /nonexistent/noonoo-xyz > /tmp/noonoo-out.txt 2>&1; then
    fail "cli tree with a bad bin must exit 1"
fi
grep -qF 'error:' /tmp/noonoo-out.txt || fail "cli bad bin must say error:"
echo "OK: cli bad bin exits 1"

if "$CRUSH_RUN" run --process -L "$ROOT/src" \
    "$ROOT/src/cli.crush" -- nope < /dev/null > /tmp/noonoo-out.txt 2>&1; then
    fail "cli unknown command must exit 1"
fi
grep -qF 'error: unknown command: nope' /tmp/noonoo-out.txt \
    || fail "cli unknown command must say so"
echo "OK: cli unknown command exits 1"

echo ""
echo "=== 4. crush-pkg check ==="
(cd "$ROOT" && "$CRUSH_PKG" check)

echo ""
echo "ALL NOONOO-CRUSH CHECKS PASSED."
