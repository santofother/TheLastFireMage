#!/usr/bin/env bash
# S22: art pipeline (town materials + dressing without collision, chicken model bounds, rune fire VFX, day env).
set -eu
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/art/tests/art_test.tscn
launch_peer art
wait_peers 60
assert_log art '^\[TEST\] ART PASSED'
assert_clean_logs
grep '^\[TEST\] art' "$OUT/art.log"
echo 'ART TEST PASSED'
