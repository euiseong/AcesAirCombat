#!/bin/bash
# Runs every check side by side, one process per part. Prints what failed and a summary.
# Usage: scripts/check.sh   (after scripts/build.sh)
set -uo pipefail
cd "$(dirname "$0")/.."
BIN=.build/release
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

# The terrain part times itself, so it comes last and alone.
for part in $("$BIN/CoreCheck" parts); do [ "$part" = terrain ] || "$BIN/CoreCheck" part "$part" > "$OUT/$part.txt" 2>&1 & done
"$BIN/ThreeWars" --aircraft-check 1 > "$OUT/aircraft.txt" 2>&1 &
for language in ko en; do
    "$BIN/ThreeWars" --map-check 1 --language $language > "$OUT/map-$language.txt" 2>&1 &
    "$BIN/ThreeWars" --session-check 1 --language $language > "$OUT/session-$language.txt" 2>&1 &
done
wait
"$BIN/CoreCheck" part terrain > "$OUT/terrain.txt" 2>&1

grep -h '^FAIL' "$OUT"/*.txt
STATUS=0
for file in "$OUT"/*.txt; do
    if grep -qE 'ALL CHECKS PASSED|all good' "$file"; then result=passed; else result=FAILED; STATUS=1; fi
    printf '%-10s %4d ok   %s\n' "$(basename "$file" .txt)" "$(grep -c '^ok' "$file")" "$result"
done
exit $STATUS
