#!/usr/bin/env bash
# S20: emotes. One offline process (wheel, pose, cancels, mage rig), then host + client (sync, no spoofing).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/emote/tests/emote_test.tscn
launch_peer emote
wait_peers 60
assert_log emote '\[TEST\] EMOTE PASSED'
launch_peer host --online --host
sleep 0.5
launch_peer client --online
wait_peers 30
assert_log host '\[TEST\] EMOTE HOST PASSED'
assert_log client '\[TEST\] EMOTE CLIENT PASSED'
if grep -En 'SCRIPT ERROR|Parse Error|ERROR:|Failed to load|\[TEST\] FAIL' "${logs[@]}"; then exit 1; fi
echo 'EMOTE TEST PASSED'
