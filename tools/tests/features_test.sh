#!/usr/bin/env bash
# S21: backlog features on the town map with bots: once with every feature on, once with every toggle off.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
TEST_SCENE=res://game/common/tests/features_test.tscn
TUNE="--tune=match.head_start_time=0.5,match.hunt_time=120,match.results_time=25,firestorm.start_time=4"
OFF="awards=off,juice=off,death_ragdoll=off,champion_crown=off,mage_power_look=off,last_stand=off,hide_muffle=off,chicken_coop=off,last_words=off,storm_compass=off,friend_launch=off,harbor_cannon=off,day_night=off,chicken_hat=off,water_waves=off,whisper_shout=off,ember_ears=off,creepy_broadcast=off,dead_seagull=off,late_join=off,mage_disguise=off,fire_rune=off,flare=off,ember_mark=off"
launch_peer on --host --name=Host --bots=3 "$TUNE" "--setting=modifier=low_gravity"
wait_peers 160
launch_peer off --host --name=Host --bots=3 "$TUNE" --features-off "--setting=$OFF"
wait_peers 160
assert_log on '\[TEST\] FEATURES PASSED'
assert_log off '\[TEST\] FEATURES PASSED'
if grep -En 'SCRIPT ERROR|Parse Error|Failed to load|\[TEST\] FAIL' "${logs[@]}"; then exit 1; fi
echo 'FEATURES TEST PASSED'
