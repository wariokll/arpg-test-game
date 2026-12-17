#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "$#" -ne 1 || -e "$1" ]]; then echo 'Usage: bash tools/balance-input-train.sh NEW_OUTPUT_DIRECTORY' >&2; exit 2; fi
out="$(mkdir -- "$1" && cd -- "$1" && pwd)"
temp="$(mktemp -d)"
trap 'rm -rf -- "$temp"' EXIT
export XDG_DATA_HOME="$temp/data" XDG_CONFIG_HOME="$temp/config" XDG_CACHE_HOME="$temp/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
for split in train train-lane; do
  if ! "${GODOT_BIN:-godot}" --headless --path "$root/game" --script "$root/tests/balance_input_profiles.gd" \
      -- "$split" > "$out/$split.log" 2>&1 || grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$out/$split.log"; then
    tail -40 "$out/$split.log" >&2
    exit 1
  fi
done
python3 "$root/tools/balance-input-summary.py" "$out" | tee "$out/summary.txt"
