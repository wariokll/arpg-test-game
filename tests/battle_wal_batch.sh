#!/usr/bin/env bash
# Strictly opt in; scratch profiles only. Never an automatic latency gate.
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
[[ $# -ge 3 && $# -le 5 ]] || { echo "Usage: $0 absolute_scratch_parent absolute_new_output faults|timing|ordinary [samples=600] [caps='1 2 4']"; exit 2; }
parent="$1" out="$2" mode="$3" samples="${4:-600}" caps="${5:-1 2 4}"
[[ "$parent" = /* && "$out" = /* && -d "$parent" && ! -e "$out" ]] || exit 2
scratch="$(mktemp -d "$parent/arpg-wal-batch.XXXXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$out" "$scratch/data" "$scratch/config" "$scratch/cache"
export XDG_DATA_HOME="$scratch/data" XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache"
bin="${GODOT_BIN:-godot}"
{
  "$bin" --version
  uname -srmo
  df -PT "$scratch"
  git -C "$repo" rev-parse HEAD
} | tee "$out/environment.txt"
invoke() { "$bin" --headless --path "$repo/game" --script "$repo/tests/battle_wal_batch.gd" -- "$@"; }
reported() {
  local label="$1" marker="$2"; shift 2
  invoke "$@" 2>&1 | tee "$out/$label.log"
  grep -Eq "$marker" "$out/$label.log"
  ! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:|^WAL BATCH FAILED' "$out/$label.log" || exit 1
}
if [[ "$mode" == timing || "$mode" == ordinary ]]; then
  for cap in $caps; do
    [[ "$cap" == 1 || "$cap" == 2 || "$cap" == 4 ]] || exit 2
    mkdir "$scratch/$cap"
    reported "cap$cap" "^WAL BATCH TIMING PASS cap=$cap " "$scratch/$cap" "$mode" "$cap" "$out/cap$cap.jsonl" "$samples"
  done
  exit
fi
[[ "$mode" == faults ]] || exit 2
mkdir "$scratch/quarantine"
for case in partial:2 partial:4 flushed:4 acked:4; do
  fault="${case%:*}" cap="${case#*:}" d="$scratch/${case//:/-}"
  mkdir "$d"
  code=0
  invoke "$d" "$fault" "$cap" "$out/$fault-$cap-visible.txt" > "$out/$fault-$cap-kill.log" 2>&1 || code=$?
  [[ "$code" == 137 ]] || { cat "$out/$fault-$cap-kill.log"; exit 1; }
  grep -q '^BATCH CUT' "$out/$fault-$cap-kill.log"
  if [[ "$fault" != acked ]]; then
    reported "$fault-$cap-lock" '^WAL BATCH LOCK PASS$' "$d" verify_locked "$cap" "$out/$fault-$cap-visible.txt"
    # This subprocess already exited. No live writer can own the empty lock.
    # Preserve it in quarantine; never clean up other path types or data files.
    [[ -d "$d/route.lock" && -z "$(ls -A "$d/route.lock")" ]]
    mv -- "$d/route.lock" "$scratch/quarantine/$fault-$cap"
  fi
  reported "$fault-$cap-resume" '^WAL BATCH FAULT PASS' "$d" "verify_$fault" "$cap" "$out/$fault-$cap-visible.txt"
done
mkdir "$scratch/mismatch"
reported mismatch '^WAL BATCH MISMATCH PASS cap=4 ' "$scratch/mismatch" mismatch 4 "$out/mismatch-visible.txt"
for case in invalid stale; do
  mkdir "$scratch/$case"
  reported "$case" "^WAL BATCH REJECTION PASS $case " "$scratch/$case" "$case" 4 "$out/$case-visible.txt"
done
echo 'WAL BATCH FAULT SUITE PASS 4 separate killed processes + verified rejection'
