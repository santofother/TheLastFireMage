#!/usr/bin/env bash
# S24: carried items stay in hands on clients, smooth loose chickens, voice range filter, late-join stance, hit rewind.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/common/tests/net_sync_test.tscn
MAP=--map=res://game/map/test_arena.tscn
launch_peer host --host --name=Host "$MAP"
sleep 0.5
launch_peer walker --join=127.0.0.1 --name=Walker --test-voice "$MAP"
wait_log host '\[TEST\] ready for late' 35
launch_peer late --join=127.0.0.1 --name=Late "$MAP"
wait_peers 30
for p in host walker late; do assert_log "$p" '\[TEST\] NETSYNC PASSED'; done
if grep -En 'SCRIPT ERROR|Parse Error|Failed to load|\[TEST\] FAIL' "${logs[@]}"; then exit 1; fi
echo 'NET SYNC TEST PASSED'
