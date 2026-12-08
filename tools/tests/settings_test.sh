#!/usr/bin/env bash
# S21 (I18): host settings. S21b: named presets (CLI + save/load/delete). CLI flips a toggle on every peer, group rules, panel tabs/search, late joiner gets values.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/match/tests/settings_test.tscn
launch_peer host --host --name=Host "--settings-preset=Testing: no storm" "--setting=storm_on=off,speed=150%"
sleep 0.5
launch_peer early --join=127.0.0.1 --name=Early
wait_log host '\[TEST\] settings flipped' 40
launch_peer late --join=127.0.0.1 --name=Late
wait_peers 70
assert_log host '\[TEST\] SETTINGS HOST PASSED'
assert_log early '\[TEST\] SETTINGS CLIENT PASSED'
assert_log late '\[TEST\] SETTINGS CLIENT PASSED'
if grep -En 'SCRIPT ERROR|Parse Error|ERROR:|Failed to load|\[TEST\] FAIL' "${logs[@]}"; then exit 1; fi
echo 'SETTINGS TEST PASSED'
