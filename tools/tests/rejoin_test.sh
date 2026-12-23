#!/usr/bin/env bash
# S21 (I29): rejoin by name keeps party points; late join refused when the host turns it off.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/scoring/tests/rejoin_test.tscn
launch_peer host --host --name=Host --bots=1 "--tune=match.head_start_time=0.5,match.hunt_time=60"
sleep 0.5
launch_peer ann1 --join=127.0.0.1 --name=Ann --autotest=7 --quit-after=7
wait_log host '\[TEST\] ann left' 40
launch_peer ann2 --join=127.0.0.1 --name=Ann --autotest=40 --quit-after=40
wait_log host '\[TEST\] round running' 40
launch_peer bob --join=127.0.0.1 --name=Bob --autotest=20 --quit-after=20
wait_log host '\[TEST\] REJOIN' 40
assert_log host '\[TEST\] REJOIN PASSED'
assert_log bob 'Rejected by host'
if grep -q 'Spawned Bob' "$OUT/host.log"; then echo 'refused joiner was spawned'; exit 1; fi # S24
kill "${pids[@]}" 2>/dev/null || true
if grep -En 'SCRIPT ERROR|Parse Error|Failed to load|\[TEST\] FAIL' "${logs[@]}"; then exit 1; fi
echo 'REJOIN TEST PASSED'
