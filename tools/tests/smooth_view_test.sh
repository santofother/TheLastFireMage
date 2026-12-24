#!/usr/bin/env bash
# S25: the local view glides between physics ticks, carried things stay in the drawn hands, hidden UI isn't rebuilt.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
"$GODOT" --headless --max-fps 144 --path "$ROOT/the-last-fire-mage" res://game/player/tests/smooth_view_test.tscn -- \
    --no-steam "--port=$PORT" --host --name=Host --map=res://game/map/test_arena.tscn >"$OUT/view.log" 2>&1 || true
grep '^\[TEST\]' "$OUT/view.log" || true
if grep -En 'SCRIPT ERROR|Parse Error|Failed to load|\[TEST\] FAIL' "$OUT/view.log"; then exit 1; fi
grep -q '\[TEST\] SMOOTHVIEW PASSED' "$OUT/view.log"
echo 'SMOOTH VIEW TEST PASSED'
