#!/usr/bin/env bash
# Opt-in; never an assertion on a shared runner's latency.
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
[[ $# -ge 2 && $# -le 3 ]] || { echo "Usage: $0 absolute_scratch_parent absolute_new_output_dir [samples=600]"; exit 2; }
parent="$1" out="$2" samples="${3:-600}"
[[ "$parent" = /* && "$out" = /* && -d "$parent" && ! -e "$out" ]] || exit 2
scratch="$(mktemp -d "$parent/arpg-wal-timing.XXXXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$out" "$scratch/data" "$scratch/config" "$scratch/cache"
export XDG_DATA_HOME="$scratch/data" XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache"
{
  "${GODOT_BIN:-godot}" --version
  uname -srmo
  df -PT "$scratch"
  git -C "$repo" rev-parse HEAD
} | tee "$out/environment.txt"
for mode in real mirror; do
  mkdir "$scratch/$mode"
  "${GODOT_BIN:-godot}" --headless --path "$repo/game" --script "$repo/tests/battle_wal_timing.gd" -- \
    "$scratch/$mode" "$mode" "$samples" "$out/$mode.jsonl" 2>&1 | tee "$out/$mode.log"
  grep -Eq '^WAL DIAGNOSTIC PASS samples=[0-9]+ warm=[0-9]+ over_tick_budget=[0-9]+$' "$out/$mode.log"
  ! grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$out/$mode.log" || exit 1
done
