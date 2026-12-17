#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "$#" -ne 4 || -e "$1" || ! "$2" =~ ^81[0-9][0-9]$ || "$2" == 8100 || ! "$3" =~ ^(0|1|both)$ || ! "$4" =~ ^(offline|live)$ ]]; then
  echo 'Usage: bash tools/balance-signature-pairs.sh NEW_OUTPUT_DIR ENGINEERING_SEED_8101_TO_8199 0|1|both offline|live' >&2
  exit 2
fi
out="$(mkdir -- "$1" && cd -- "$1" && pwd)"
temp="$(mktemp -d)"
trap 'rm -rf -- "$temp"' EXIT
export XDG_DATA_HOME="$temp/data" XDG_CONFIG_HOME="$temp/config" XDG_CACHE_HOME="$temp/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
jobs=(unstamped isolated)
if [[ "$4" == live ]]; then jobs+=(live-benefit live-price live-coverage); fi
for job in "${jobs[@]}"; do
  mode="${job%%-*}"
  probe=benefit
  if [[ "$mode" == live ]]; then probe="${job#*-}"; fi
  mkdir "$temp/$job"
  if ! "${GODOT_BIN:-godot}" --headless --path "$root/game" --script "$root/tests/balance_signature_pairs.gd"       -- "$mode" "$temp/$job" "$2" "$3" "$probe" > "$out/$job.log" 2>&1 ||
      grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$out/$job.log"; then
    tail -30 "$out/$job.log" >&2
    exit 1
  fi
  grep -Fxq "SIGNATURE BALANCE PASS $mode" "$out/$job.log"
done
python3 "$root/tools/balance-signature-summary.py" "$out" "$2" "$3" "$4" | tee "$out/summary.txt"
