#!/usr/bin/env bash
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/arpg-battle-resume.XXXXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
export XDG_DATA_HOME="$scratch/data" XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache"
bin="${GODOT_BIN:-godot}"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
if [[ "${RESUME_ALREADY_IMPORTED:-0}" == 0 ]]; then
  "$bin" --headless --path "$repo/game" --editor --import --quit > "$scratch/import.log" 2>&1
  ! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$scratch/import.log" || { cat "$scratch/import.log"; exit 1; }
fi
run() {
  "$bin" --headless --path "$repo/game" --script "$repo/tests/battle_resume.gd" -- "$scratch/$1" "$2" 2>&1 | tee "$scratch/$1-$2.log"
  ! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:|^FAIL' "$scratch/$1-$2.log" || exit 1
  grep -Fxq "BATTLE RESUME PASS $2" "$scratch/$1-$2.log"
}
stop_process() {
  local code=0
  mkdir "$scratch/$1"
  "$bin" --headless --path "$repo/game" --script "$repo/tests/battle_resume.gd" -- "$scratch/$1" "$2" > "$scratch/$1-$2.log" 2>&1 || code=$?
  [[ "$code" == 137 ]] || { cat "$scratch/$1-$2.log"; exit 1; }
  grep -q '^CUT ' "$scratch/$1-$2.log"
  ! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:|^FAIL' "$scratch/$1-$2.log" || exit 1
}
mkdir -- "$scratch/clean"
run clean prepare_clean
run clean resume_clean
stop_process wounded prepare
cp -a -- "$scratch/wounded" "$scratch/bad"
cp -a -- "$scratch/wounded" "$scratch/gone"
for progress in "$scratch/bad/battle_progress"/*.frames; do
  printf '\xff' | dd of="$progress" bs=1 seek=1 count=1 conv=notrunc status=none
done
mkdir -- "$scratch/quarantine"
mv -- "$scratch/gone/battle_progress/"*.frames "$scratch/quarantine/"
run wounded resumed
run bad corrupt
run gone missing
for fault in partial flush; do
  stop_process "$fault" "during_$fault"
  run "$fault" locked
  # The test child has exited; no other writer is alive. Preserve the orphan
  # lock in quarantine. No work-in-progress frames or route records removed.
  mv -- "$scratch/$fault/route.lock" "$scratch/quarantine/$fault.lock"
done
run partial resumed
run flush resumed_flushed
stop_process pending terminal_pending
run pending terminal_restore
mkdir -- "$scratch/timing"
run timing measure
echo 'BATTLE RESUME SUITE PASS 4 distinct SIGKILL processes'
