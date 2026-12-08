#!/usr/bin/env bash
# S21 (I07, I04): a dead client's seagull spawns with client authority and syncs; the client's shout reach arrives.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/spectator/tests/seagull_test.tscn
TUNE="--tune=match.head_start_time=0.5,match.hunt_time=60"
launch_peer host --host --name=Host --bots=1 "$TUNE"
sleep 0.5
launch_peer client --join=127.0.0.1 --name=Gull --test-voice --voice-reach=2
wait_peers 70
assert_log host '\[TEST\] SEAGULL PASSED'
assert_log client '\[TEST\] SEAGULL PASSED'
if grep -En 'SCRIPT ERROR|Parse Error|Failed to load|\[TEST\] FAIL' "${logs[@]}"; then exit 1; fi
echo 'SEAGULL TEST PASSED'
