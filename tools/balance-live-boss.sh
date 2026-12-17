#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "$#" -ne 1 || -e "$1" ]]; then echo 'Usage: bash tools/balance-live-boss.sh NEW_OUTPUT_DIRECTORY' >&2; exit 2; fi
out="$(mkdir -- "$1" && cd -- "$1" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
for split in train control heldout; do
  if ! "${GODOT_BIN:-godot}" --headless --path "$root/game" --script "$root/tests/balance_live_boss.gd" -- "$split" > "$out/$split.log" 2>&1 ||
    grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$out/$split.log"; then
    tail -40 "$out/$split.log" >&2; exit 1
  fi
  grep -Fxq "LIVE BALANCE PASS $split" "$out/$split.log"
done
python3 "$root/tools/balance-live-summary.py" "$out" | tee "$out/summary.txt"
