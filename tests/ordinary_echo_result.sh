#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
[[ $# == 2 && "$1" == /* && -d "$1" && ! -L "$1" ]] || exit 2
fence=$(realpath -- "$1")
evidence=$(realpath -- "$2")
[[ "$fence" == "$1" && "${fence##*/}" == arpg-echo-result.* && -z $(find "$fence" -mindepth 1 -maxdepth 1 -print -quit) ]] || exit 2
[[ "$evidence" == "$2" && "${evidence%/*}" == "${fence%/*}" && "${evidence##*/}" == arpg-heart-evidence.* ]] || exit 2
case "$fence" in "$repo"|"$repo"/*) exit 2;; esac
for phase in record cold; do
  grep -Eq "^ORDINARY RETREAT $phase checks=[1-9][0-9]* failures=0$" "$evidence/$phase.log"
done
godot=${GODOT_BIN:-godot}
mkdir -m 700 -- "$fence"/{home,config,cache,tmp}
export HOME="$fence/home" XDG_CONFIG_HOME="$fence/config" XDG_CACHE_HOME="$fence/cache"
export TMPDIR="$fence/tmp" ARPG_ECHO_TEST_ROOT="$fence"
check_log() {
  local log=$1 marker=$2
  if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$log"; then return 1; fi
  grep -Eq "$marker" "$log"
}
run_echo() {
  local name=$1
  XDG_DATA_HOME="$data" timeout --kill-after=5s 36s "$godot" --headless --path "$repo/game" --quit-after 600 \
    --script "$repo/tests/ordinary_echo_result.gd" -- "$name" "$fence" 2>&1 | tee "$fence/$name.log"
  check_log "$fence/$name.log" "^ORDINARY ECHO RESULT $name checks=[1-9][0-9]* failures=0$"
}
copy_case() {
  local name=$1 src="$evidence/profiles/$2"
  [[ "$(realpath -- "$src")" == "$src" && -f "$src/genesis" && -z $(find "$src" ! -type d ! -type f -print -quit) ]] || exit 2
  data="$fence/$name-appdata"
  local user="$data/godot/app_userdata/ARPG Test Game"
  mkdir -p -- "$user"
  cp -a -- "$src" "$user/expedition_v2"
}
copy_case echo route_boss_victory/boss_win
run_echo echo
run_echo echo-cold
copy_case neutral economy_open_1/boss_win
run_echo neutral
copy_case death route_boss_victory/boss_death
run_echo death
copy_case gate-lift route_dead/gate_lift
run_echo gate-lift
copy_case empty-lift route_dead/empty_lift
run_echo empty-lift
copy_case gate-death route_dead/boss_death
run_echo gate-death
data="$fence/campaign-proof.legacy"
mkdir -m 700 -- "$data"
for phase in source live; do
  XDG_DATA_HOME="$data" timeout --kill-after=5s 130s "$godot" --headless --path "$repo/game" \
    --script "$repo/tests/campaign_launcher.gd" -- "$phase" 2>&1 | tee "$fence/legacy-$phase.log"
  check_log "$fence/legacy-$phase.log" "^CAMPAIGN LAUNCHER $phase checks=[1-9][0-9]* failures=0$"
done
run_echo legacy
copy_case landing route_boss_victory/boss_win
run_echo landing-launch
run_echo landing-cold
