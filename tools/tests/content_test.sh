#!/usr/bin/env bash
# S21 phase 6: lobby games (I28), world events (I10) and chicken rebirth (I08) on the town map with idle bots;
# once with them on, once with lobby_games/world_event off and no modifier.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/events/tests/content_test.tscn
TUNE="--tune=match.head_start_time=0.5,match.hunt_time=60,match.results_time=5,events.event_time_left=55,events.warning_time=2,events.tide_time=9"
launch_peer on --host --name=Host --bots=2 "$TUNE" "--setting=storm_on=off,world_event=high_tide,modifier=chicken_rebirth"
wait_peers 100
launch_peer off --host --name=Host --bots=2 "$TUNE" --content-off "--setting=storm_on=off,world_event=off,lobby_games=off,modifier=none"
wait_peers 100
assert_log on '\[TEST\] CONTENT PASSED'
assert_log off '\[TEST\] CONTENT PASSED'
if grep -En 'SCRIPT ERROR|Parse Error|Failed to load|\[TEST\] FAIL' "${logs[@]}"; then exit 1; fi
echo 'CONTENT TEST PASSED'
