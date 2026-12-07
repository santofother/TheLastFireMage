#!/usr/bin/env bash
# funky-physics: docks lobby over the network (pier spawn, stall E -> panel, wardrobe, grab/throw, Esc START).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/lobby/tests/lobby_test.tscn
launch_peer host --host --name=Host
sleep 0.5
launch_peer client --join=127.0.0.1 --name=Client
wait_peers 90
assert_log host '\[TEST\] LOBBY PASSED'
assert_log client '\[TEST\] LOBBY CLIENT PASSED'
if grep -En 'SCRIPT ERROR|Parse Error|ERROR:|Failed to load|\[TEST\] FAIL' "${logs[@]}"; then exit 1; fi
echo 'LOBBY TEST PASSED'
