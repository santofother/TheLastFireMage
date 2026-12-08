#!/usr/bin/env bash
# S21 parkour v2: ledge catch on/off, every rooftop plank walked and every step-up climbed by a bot on the town
# map, then the `parkour_routes` setting off. Standalone scene, no network.
set -u
GODOT="${GODOT:-/Users/santofothergill/Downloads/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LOG="$(mktemp -t lastmage_parkour)"
"$GODOT" --headless --quit-after 9000 --path "$ROOT/the-last-fire-mage" res://game/world/tests/parkour_test.tscn -- --no-steam >"$LOG" 2>&1
result=$?
grep '^\[TEST\]' "$LOG"
if grep -E 'SCRIPT ERROR|Parse Error|Failed to load' "$LOG"; then
    echo "PARKOUR TEST FAILED (errors, log: $LOG)"; exit 1
fi
if [ "$result" -eq 0 ] && grep -q '^\[TEST\] PARKOUR PASSED' "$LOG"; then
    echo 'PARKOUR TEST PASSED'; exit 0
fi
echo "PARKOUR TEST FAILED (log: $LOG)"; exit 1
