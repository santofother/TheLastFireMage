#!/usr/bin/env bash
# S21 phase 5: planned storm rings, bucket brigade (I02) and escape boat (I01) on the town map with idle bots;
# once with the objectives on, once with escape_boat/bucket_brigade off.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/objectives/tests/objectives_test.tscn
TUNE="--tune=match.head_start_time=0.5,match.hunt_time=70,match.results_time=5,firestorm.start_time=1,firestorm.final_hold_time=4,firestorm.ring_count=3,objectives.boat_arrive_time=1.5,objectives.boat_board_time=2.5"
launch_peer on --host --name=Host --bots=3 "$TUNE" "--setting=boat_parts=3,boat_call_stage=2"
wait_peers 130
launch_peer off --host --name=Host --bots=3 "$TUNE" --objectives-off "--setting=escape_boat=off,bucket_brigade=off,boat_parts=3"
wait_peers 130
assert_log on '\[TEST\] OBJECTIVES PASSED'
assert_log off '\[TEST\] OBJECTIVES PASSED'
if grep -En 'SCRIPT ERROR|Parse Error|Failed to load|\[TEST\] FAIL' "${logs[@]}"; then exit 1; fi
echo 'OBJECTIVES TEST PASSED'
