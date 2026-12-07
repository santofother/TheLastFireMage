#!/usr/bin/env bash
# funky-physics: grab/carry/throw/wriggle, slap, flop, ragdoll, prop kick, trampoline, fish (one offline process).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/funky/tests/funky_test.tscn
launch_peer funky
wait_peers 90
assert_log funky '\[TEST\] FUNKY PASSED'
if grep -En 'SCRIPT ERROR|Parse Error|ERROR:|Failed to load|\[TEST\] FAIL' "${logs[@]}"; then exit 1; fi
echo 'FUNKY TEST PASSED'
